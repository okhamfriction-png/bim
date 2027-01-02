// La journée heure par heure : une seule liste, pas de doublon avec l'agenda, le compte des huit heures,
// et une journée qui se décale.
import 'dart:convert';

import 'package:bim/heures.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final jour = DateTime(2027, 3, 2); // un mardi

Task revient(String title, {String domain = 'Contenu', Map<String, dynamic> meta = const {}}) => Task(
    title: title,
    domain: domain,
    source: 'essai',
    meta: {'type': 'video', 'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'depuis': '2026-01-01', ...meta});

Map<String, dynamic> date(int start, String label, [Map<String, dynamic> plus = const {}]) =>
    {'id': '$start-$label', 'date': '2027-03-02', 'start': start, 'label': label, ...plus};

List<Ligne> compose(List<Task> taches,
        {List<Map<String, dynamic>> dates = const [],
        List<Block> blocs = const [],
        List<Task> faites = const [],
        List<Task> retirees = const [],
        List<Map<String, dynamic>> google = const []}) =>
    composerJour(jour,
        agenda: Schedule(events: dates.toList(), blocks: blocs.toList(), since: 0),
        restent: taches,
        faites: faites,
        retirees: retirees,
        google: google);

/// « 9:00 Relance pro 60 » : de quoi lire une journée d'un coup.
List<String> lire(List<Ligne> l) => [
      for (final x in l)
        '${x.debut == null ? '?' : '${x.debut! ~/ 60}:${(x.debut! % 60).toString().padLeft(2, '0')}'} ${x.nom} ${x.duree}'
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Les essais se croient sur Android : pas de notifications à poser ici.
  setUpAll(() => debugDefaultTargetPlatformOverride = TargetPlatform.macOS);
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  group('une ligne d\'agenda qui nomme une tâche lui donne son heure', () {
    test('deux tâches dans la même ligne se la partagent, dans l\'ordre où elle les nomme', () {
      final l = compose([
        revient('💻 Révisions IT', domain: 'Mission'),
        revient('Relance pro', domain: 'Mission'),
      ], dates: [
        date(540, '📞 Relance pro puis révision IT'),
        date(660, '✍️ Café · trame YouTube en 7 repères'),
      ]);
      expect(lire(l), ['9:00 Relance pro 60', '10:00 💻 Révisions IT 60', '11:00 Café 60']);
      expect(l.last.detail, 'trame YouTube en 7 repères');
    });

    test('un morceau avec son heure à lui place la tâche, et le reste de la ligne reste', () {
      final l = compose([revient('📲 Story + prospects')],
          dates: [date(420, '☕ Réveil · 7 h 30 story et prospects · départ 8 h'), date(540, 'Point')]);
      expect(lire(l), ['7:00 Réveil 120', '7:30 📲 Story + prospects 30', '9:00 Point 60']);
      expect(l.first.detail, 'départ 8 h');
    });

    test('retirée, la ligne s\'en va ; l\'heure écrite pour une autre lui reste, et rien d\'autre ne bouge', () {
      final dates = [
        date(420, '☕ Réveil · 7 h 30 story et prospects · départ 8 h', {'retire': true}),
        date(540, 'Point'),
        date(660, 'Trame courte', {'retire': true}),
      ];
      expect(lire(compose([revient('📲 Story + prospects'), revient('Trame YouTube')], dates: dates)),
          ['? Trame YouTube 60', '7:30 📲 Story + prospects 30', '9:00 Point 120']);
    });

    test('le premier mot suffit à une tâche qui revient, pas à une tâche simple', () {
      final dates = [date(660, '✍️ Trame courte · près de chez toi')];
      expect(lire(compose([revient('✍️ Trame YouTube')], dates: dates)), ['11:00 ✍️ Trame YouTube 60']);
      expect(lire(compose([Task(title: 'Trame du livre')], dates: dates)), ['? Trame du livre 60', '11:00 Trame courte 60']);
    });

    test('un bloc fixe aussi ; faite ou retirée, sa ligne ne revient pas', () {
      final bloc = Block(id: 'rue', days: [2], start: 840, end: 1020, label: '🎤 Osmo · Micro-trottoir');
      final t = revient('🎤 Micro-trottoir · Vlog');
      expect(lire(compose([t], blocs: [bloc])), ['14:00 🎤 Micro-trottoir · Vlog 180']);
      expect(compose([], blocs: [bloc], faites: [t]).single.faite, isTrue);
      expect(compose([], blocs: [bloc], retirees: [t]), isEmpty);
      expect(lire(compose([], blocs: [bloc])), ['14:00 Osmo 180']);
    });

    test('l\'heure qu\'il a posée passe devant celle de l\'agenda', () {
      final t = revient('Relance pro', meta: {'heures': {'2027-03-02': 600}});
      expect(lire(compose([t], dates: [date(540, 'Relance pro')])), ['10:00 Relance pro 60']);
    });
  });

  group('le travail effectif', () {
    test('ni le sport, ni le réveil, ni le café, ni le temps libre', () {
      final l = compose([
        revient('Montage', meta: {'heure': 600, 'duree': 120}),
        revient('Étendre le linge', domain: 'Personnel', meta: {'heure': 900}),
      ], dates: [
        date(420, '☕ Réveil · départ 8 h'),
        date(480, '🏋️ Musculation'),
        date(960, 'Temps libre · caméra rangée'),
        date(1110, '🎥 YouTube · prise en extérieur'),
        date(1260, '📖 Lecture et détente'),
      ]);
      expect({for (final x in l) if (x.travail) x.nom}, {'Montage', 'YouTube'});
      expect(minutesDeTravail(l), 120 + 150);
    });

    test('deux choses en même temps ne comptent qu\'une fois ; faites, elles comptent toujours', () {
      final a = revient('Montage', meta: {'heure': 600, 'duree': 120});
      final b = revient('Trame', meta: {'heure': 660, 'duree': 120});
      expect(minutesDeTravail(compose([a, b])), 180);
      expect(travailDe(compose([b], faites: [a])), [(600, 660, true), (660, 780, false)]);
    });

    test('sans heure, elle ne compte pas encore ; ce qu\'il a choisi l\'emporte', () {
      expect(minutesDeTravail(compose([Task(title: 'Montage', domain: 'Contenu')])), 0);
      final sport = revient('Sport', domain: 'Personnel', meta: {'heure': 600, 'travail': true});
      expect(minutesDeTravail(compose([sport])), 60);
    });
  });

  group('décaler', () {
    List<Ligne> journee([List<Map<String, dynamic>> google = const []]) => compose([
          revient('Relance', meta: {'heure': 480, 'duree': 120}),
          revient('Trame', meta: {'heure': 600, 'duree': 180}),
          revient('Montage', meta: {'heure': 780, 'duree': 180}),
        ], dates: [
          date(960, 'Temps libre'),
          date(1110, '📖 Lecture'),
          date(1290, 'Coucher'),
        ], google: google);

    test('de 8 h à 11 h : tout suit, huit heures de travail, fini à 19 h', () {
      final l = journee();
      expect(finDuTravail(l), 16 * 60);
      final apres = avecHeures(l, decaler(l, 11 * 60));
      expect((apres.first.nom, apres.first.debut), ('Relance', 660));
      expect((minutesDeTravail(apres), finDuTravail(apres)), (480, 19 * 60));
    });

    test('le temps libre se laisse grignoter, la soirée ne bouge pas', () {
      final h = decaler(journee(), 11 * 60);
      expect(h['e:1290-Coucher'], isNull);
      expect(h['e:1110-📖 Lecture'], 1110 + 30); // trois heures de retard, deux et demie de temps libre
    });

    test('un rendez-vous se contourne', () {
      final l = journee([
        {'a': 'x', 'u': '1', 's': 13 * 60, 'e': 14 * 60, 't': 'Entretien'}
      ]);
      final h = decaler(l, 11 * 60);
      expect(h.keys.any((k) => k.startsWith('g:')), isFalse);
      final apres = {for (final x in avecHeures(l, h)) x.nom: x.debut};
      expect((apres['Relance'], apres['Trame'], apres['Montage']), (660, 14 * 60, 17 * 60));
    });

    test('plus tôt aussi ; à la même heure, rien', () {
      final l = journee();
      expect(decaler(l, 480), isEmpty);
      expect(decaler(l, 420).values.first, 420);
    });
  });

  test('la prochaine heure libre', () {
    final l = compose([revient('Montage', meta: {'heure': 600, 'duree': 120})]);
    expect(heureLibre(l, jour, DateTime(2027, 3, 2, 9, 20)), 12 * 60);
    expect(heureLibre(l, jour, DateTime(2027, 3, 1, 9, 20)), 9 * 60);
  });

  group('poser une ligne : jamais deux à la même heure', () {
    // « 14:00 Défi 75 » : une journée écrite d'un trait.
    List<Ligne> jour(List<(int, String, int)> l) => compose(
        [for (final (h, nom, long) in l) Task(id: nom, title: nom, domain: 'Mission', meta: {'heures': {'2027-03-02': h}, 'duree': long})]);
    Ligne de(List<Ligne> l, String nom) => l.firstWhere((x) => x.nom == nom);
    List<Object> pose(List<Ligne> l, String nom, int h, [int? duree]) {
      final p = poser(l, de(l, nom), h, duree: duree);
      return [p.heure, {for (final e in p.suite.entries) e.key.substring(2): e.value}];
    }

    test('celle qui était là passe après, et un trou absorbe le reste', () {
      final l = jour([(600, 'Relance', 60), (840, 'Ben', 60), (900, 'Appels', 30), (1020, 'Lecture', 60)]);
      expect(pose(l, 'Relance', 840, 75), [840, {'Ben': 915, 'Appels': 975}]);
      expect(pose(l, 'Relance', 780), [780, <String, int>{}]);
      expect(pose(l, 'Relance', 600), [600, <String, int>{}]);
    });

    test('déjà à la même heure : reposer l\'une pousse l\'autre', () {
      final l = jour([(840, 'Ben', 60), (840, 'Défi', 75)]);
      expect(pose(l, 'Défi', 840), [840, {'Ben': 915}]);
      expect(pose(l, 'Ben', 840), [840, {'Défi': 900}]);
    });

    test('au milieu d\'une ligne commencée avant : juste derrière elle', () {
      final l = jour([(600, 'Relance', 60), (720, 'Trame', 120), (840, 'Ben', 60)]);
      expect(pose(l, 'Relance', 780), [840, {'Ben': 900}]);
    });

    test('un rendez-vous ne bouge pas : on passe derrière, et la suite le contourne', () {
      final l = [
        ...compose([
          for (final (h, nom) in [(600, 'Relance'), (780, 'Trame')])
            Task(id: nom, title: nom, domain: 'Mission', meta: {'heures': {'2027-03-02': h}, 'duree': 60}),
        ], dates: [date(840, '🩺 Médecin', {'duree': 60})]),
      ];
      expect(l.last.fixe, isTrue);
      expect(pose(l, 'Relance', 870), [900, <String, int>{}]);
      expect(pose(l, 'Relance', 780), [780, {'Trame': 900}]);
    });

    test('le réveil se partage, un rappel ne pousse personne, et rien ne passe minuit', () {
      final l = compose([Task(id: 'Story', title: 'Story', meta: {'heures': {'2027-03-02': 600}, 'duree': 30})],
          dates: [date(420, '⏰ Réveil', {'duree': 120})]);
      expect(pose(l, 'Story', 450), [450, <String, int>{}]);
      final soir = jour([(600, 'A', 120), (1350, 'B', 60), (1410, 'C', 60)]);
      expect(pose(soir, 'A', 1350), [1350, {'B': 1410, 'C': 1410}]);
    });
  });

  group('dans l\'appli', () {
    final auj = ymd(DateTime.now());
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await store.load();
      store.tasks.clear();
      store.schedule = Schedule();
    });
    Ligne ligne(String nom) => store.journee().firstWhere((x) => x.nom == nom);

    test('placer une tâche qui revient : la première fois son habitude, ensuite ce jour-là', () {
      final t = revient('Compliment');
      store.add(t);
      final undo = store.placer(ligne('Compliment'), DateTime.now(), 600)!;
      expect((t.heure, t.heures.length), (600, 0));
      store.placer(ligne('Compliment'), DateTime.now(), 660);
      expect((t.heure, t.heures[auj], ligne('Compliment').debut), (600, 660, 660));
      undo();
      expect((t.heure, t.heures.length), (null, 0));
    });

    test('mettre une ligne pousse un bloc et une date ce jour-là, et tout revient', () {
      final t = revient('Défi', meta: {'heure': 540, 'duree': 75});
      store.add(t);
      store.schedule.blocks.add(Block(id: 'b', days: [DateTime.now().weekday], start: 915, end: 975, label: 'Musculation'));
      store.schedule.events.add({'id': 'a', 'date': auj, 'start': 840, 'duree': 60, 'label': 'Ben'});
      final m = store.mettre(ligne('Défi'), DateTime.now(), 840)!;
      expect([m.heure, m.suite], [840, [('Ben', 915), ('Musculation', 975)]]);
      expect((ligne('Défi').debut, ligne('Ben').debut, ligne('Musculation').debut), (840, 915, 975));
      expect((ligne('Ben').duree, ligne('Musculation').duree, t.heure), (60, 60, 540));
      expect(store.mettre(ligne('Défi'), DateTime.now(), 840), isNull);
      m.undo();
      expect((ligne('Défi').debut, ligne('Ben').debut, ligne('Musculation').debut), (540, 840, 915));
      expect(t.heures, isEmpty);
    });

    test('une habitude garde l\'heure choisie ; ce jour-là, elle prend celle où il y a de la place', () {
      final t = revient('Révisions', meta: {'duree': 60});
      store.add(t);
      store.schedule.events.add({'id': 'a', 'date': auj, 'start': 600, 'duree': 120, 'label': 'Tri'});
      final m = store.mettre(ligne('Révisions'), DateTime.now(), 660, toujours: true)!;
      expect((t.heure, t.heures[auj], m.heure), (660, 720, 720));
      m.undo();
      expect((t.heure, t.heures.length), (null, 0));
    });

    test('une tâche remise dans To do oublie son heure', () {
      final t = Task(title: 'Virement', domain: 'Personnel');
      store.add(t);
      store.poserLe(t, DateTime.now(), heure: 900);
      expect(ligne('Virement').debut, 900);
      store.poserLe(t, null);
      expect(t.meta.containsKey('heures'), isFalse);
    });

    test('une date et un bloc se déplacent sans changer de durée, et reviennent', () {
      final j = DateTime.now().weekday;
      store.schedule.blocks.add(Block(id: 'b', days: [j], start: 600, end: 690, label: 'Musculation'));
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 780, 'label': 'Tri'},
        {'id': 'z', 'date': auj, 'start': 840, 'label': 'Pause'},
      ]);
      expect((ligne('Tri').duree, ligne('Musculation').duree), (60, 90));
      final retours = [
        store.placer(ligne('Tri'), DateTime.now(), 1080)!,
        store.placer(ligne('Musculation'), DateTime.now(), 660)!,
      ];
      expect((ligne('Tri').debut, ligne('Tri').duree), (1080, 60));
      expect((ligne('Musculation').debut, ligne('Musculation').duree), (660, 90));
      for (final r in retours) {
        r();
      }
      expect((ligne('Tri').debut, ligne('Musculation').debut), (780, 600));
      expect(store.schedule.events.first.containsKey('start0'), isFalse);
    });

    // ---- Un autre jour, cette fois-ci seulement ----
    DateTime plus(int n) => DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day + n);
    final demain = plus(1), dem = ymd(demain);
    List<(String, int?, int)> lues([DateTime? d]) => [for (final x in store.journee(d)) (x.nom, x.debut, x.duree)];
    List<Map<String, dynamic>> sansDate() =>
        [for (final e in store.schedule.events) {...e}..remove('at')];

    test('un bloc fixe mis demain : il quitte aujourd\'hui, son créneau et les autres jours restent', () {
      store.schedule.blocks.add(Block(id: 'b', days: [DateTime.now().weekday], start: 600, end: 690, label: 'Musculation'));
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 540, 'label': 'Point'},
        {'id': 'z', 'date': auj, 'start': 840, 'label': 'Pause'},
        {'id': 'm', 'date': dem, 'start': 1020, 'label': 'Tri'},
      ]);
      final avant = lues(), la = lues(demain), bloc = '${store.schedule.blocks.first.toJson()}';
      final m = store.deplacer(ligne('Musculation'), demain, 1020, duree: 60);
      // « Point » durait jusqu'à elle : rien ne change.
      expect(lues(), [('Point', 540, 60), ('Pause', 840, 60)]);
      expect(lues(demain), [('Musculation', 1020, 60), ('Tri', 1080, 60)]);
      expect((m.heure, m.suite.length, m.suite.first), (1020, 1, ('Tri', 1080)));
      expect('${store.schedule.blocks.first.toJson()}', bloc);
      expect(lues(plus(7)), [('Musculation', 600, 90)]);
      m.undo();
      expect((lues().toString(), lues(demain).toString()), (avant.toString(), la.toString()));
    });

    test('une date mise demain : sa voisine garde sa durée, rien ne se recopie, et elle peut revenir', () {
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 540, 'label': 'Point'},
        {'id': 'b', 'date': auj, 'start': 600, 'label': 'Tri'},
        {'id': 'c', 'date': dem, 'start': 840, 'label': 'Relance'},
        {'id': 'd', 'date': dem, 'start': 960, 'label': 'Pause'},
      ]);
      final avant = sansDate(), la = lues(demain);
      final m = store.deplacer(ligne('Tri'), demain, 900, duree: 30);
      expect(lues(), [('Point', 540, 60)]);
      expect([for (final x in lues(demain)) (x.$1, x.$3)], [('Relance', 120), ('Tri', 30), ('Pause', 60)]);
      expect(store.schedule.events.length, 4);
      // La copie du dépôt, plus ancienne, ne la ramène pas.
      store.mergeSchedule(Schedule(events: [for (final e in avant) {...e}]));
      expect(lues(), [('Point', 540, 60)]);
      // Revenue chez elle, elle n'a plus rien d'une déplacée.
      final r = store.deplacer(store.journee(demain).firstWhere((x) => x.nom == 'Tri'), DateTime.now(), 720);
      final tri = store.schedule.events.firstWhere((e) => e['id'] == 'b');
      expect((tri['date'], tri['date0'], ligne('Tri').debut), (auj, null, 720));
      r.undo();
      m.undo();
      expect([for (final e in sansDate()) e..removeWhere((_, v) => v == null)], avant);
      expect(lues(demain), la);
    });

    test('un rappel mis demain ; s\'il revient, seule cette fois-ci bouge', () {
      Map<String, dynamic> rappel(String id, Map<String, dynamic> plus) =>
          {'id': id, 'date': auj, 'start': 900, 'label': id, 'rappel': true, 'done': false, ...plus};
      store.schedule.events.addAll([
        rappel('Noémie', {'date': ymd(plus(-2))}),
        rappel('Loyer', {'repeat': 'semaine', 'days': [DateTime.now().weekday]}),
      ]);
      expect(ligne('Noémie').debut, -2); // en retard
      final un = store.deplacer(ligne('Noémie'), demain, 960), deux = store.deplacer(ligne('Loyer'), demain, 900);
      expect(lues(), isEmpty);
      expect(lues(demain), [('Loyer', 900, 0), ('Noémie', 960, 0)]);
      expect(store.schedule.events.firstWhere((e) => e['id'] == 'Loyer')['date'], ymd(plus(7)));
      expect(store.journee(demain).first.fiche!['repeat'], isNull);
      deux.undo();
      un.undo();
      expect(lues(), [('Noémie', -2, 0), ('Loyer', 900, 0)]);
      expect(lues(demain), isEmpty);
    });

    test('l\'heure proposée ailleurs : la sienne si elle est libre, sinon la prochaine où elle tient', () {
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 540, 'duree': 60, 'label': 'Point'},
        {'id': 'b', 'date': auj, 'start': 840, 'duree': 60, 'label': 'Tri'},
        {'id': 'c', 'date': dem, 'start': 540, 'duree': 90, 'label': 'Relance'},
      ]);
      expect(heureAilleurs(store.journee(demain), ligne('Tri'), demain), 840);
      expect(heureAilleurs(store.journee(demain), ligne('Point'), demain), 660);
      // Deux heures n'entrent pas dans un trou d'une heure ; une journée pleine garde son heure à elle.
      Ligne x(int debut, int duree, {bool fixe = false}) => Ligne(Sorte.date, 'x$debut', 'x', debut, duree, fixe: fixe);
      final deux = Ligne(Sorte.date, 'p', 'Point', 540, 120);
      expect(heureAilleurs([x(540, 60), x(660, 60, fixe: true)], deux, demain), 720);
      expect(heureAilleurs([x(480, 60), x(600, 60, fixe: true)], deux, demain), 660);
      expect(heureAilleurs([x(480, 960)], ligne('Tri'), demain), 840);
    });

    test('une ligne d\'agenda se coche : faite, dans l\'historique, sans point pour le repos', () {
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 480, 'label': '🏋️ Musculation'},
        {'id': 'b', 'date': auj, 'start': 600, 'label': '🎥 YouTube · prise'},
      ]);
      final undo = store.cocherLigne(ligne('Musculation'), DateTime.now());
      expect(ligne('Musculation').faite, isTrue);
      expect(store.valueToday, 0);
      store.cocherLigne(ligne('YouTube'), DateTime.now());
      expect(store.valueToday, 1);
      expect(store.history().map((d) => d.task.title), containsAll(['Musculation', 'YouTube · prise']));
      undo();
      expect(ligne('Musculation').faite, isFalse);
      // Décochée depuis l'historique, elle ne devient pas une tâche du To do.
      store.toggleDone(store.tasks.firstWhere((t) => t.title == 'YouTube · prise'));
      expect(ligne('YouTube').faite, isFalse);
      expect(store.todayTasks(), isEmpty);
    });

    test('décaler la journée, puis annuler', () {
      store.add(revient('Montage', meta: {'heure': 480, 'duree': 120}));
      store.schedule.events.add({'id': 'a', 'date': auj, 'start': 600, 'label': '🎥 YouTube · prise'});
      final undo = store.decalerA(DateTime.now(), 660);
      expect((ligne('Montage').debut, ligne('YouTube').debut), (660, 780));
      undo();
      expect((ligne('Montage').debut, ligne('YouTube').debut), (480, 600));
    });

    // ---- Échanger ----
    final sem = DateTime.now().weekday, autre = sem % 7 + 1; // aujourd'hui, demain
    String fige() => jsonEncode([
          for (final t in store.tasks) [t.meta, t.pickedOn],
          '${lues()}',
          '${lues(demain)}',
        ]);
    List<Ligne> choix(Ligne x) =>
        remplacants(store.journee(), x, DateTime.now(), taches: store.tasks, agenda: store.schedule);
    Ligne pour(Ligne x, String nom) => choix(x).firstWhere((y) => y.nom == nom);
    // L'heure qu'il est compte : chaque essai se joue à une heure choisie.
    DateTime a(int h) => DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day, h, 30);
    Mise echange(String x, String y, [int h = 8]) => store.echanger(ligne(x), pour(ligne(x), y), a(h), a(h));

    test('échanger : l\'autre prend son heure et son temps, ce jour-là seulement, et tout revient', () {
      store.tasks.addAll([
        revient('Impro de rue', meta: {'heure': 900, 'duree': 90}),
        revient('Maxime', meta: {'jours': [autre]}),
        revient('Montage', meta: {'heure': 990}),
      ]);
      final avant = fige(), m = echange('Impro de rue', 'Maxime');
      expect(lues(), [('Maxime', 900, 90), ('Montage', 990, 60)]);
      expect((m.heure, m.suite.length), (900, 0));
      expect([for (final x in store.journee(plus(7))) x.nom], ['Impro de rue', 'Montage']);
      expect(lues(demain).first, ('Maxime', null, 60));
      expect(lues(demain)[1], ('Impro de rue', 900, 90));
      m.undo();
      expect(fige(), avant);
    });

    test('échanger deux tâches de la journée : chacune prend l\'heure de l\'autre, et la suite se pousse', () {
      store.tasks.addAll([
        revient('Impro', meta: {'heure': 900}),
        revient('Maxime', meta: {'heure': 540, 'duree': 120}),
        revient('Montage', meta: {'heure': 960}),
      ]);
      final avant = fige(), m = echange('Impro', 'Maxime');
      expect(lues(), [('Impro', 540, 60), ('Maxime', 900, 120), ('Montage', 1020, 60)]);
      expect(m.heure, 900);
      expect(m.suite, [('Impro', 540), ('Montage', 1020)]);
      expect([for (final t in store.tasks) t.heure], [900, 540, 960]);
      m.undo();
      expect(fige(), avant);
    });

    test('rien d\'autre ne bouge, même ce qui se chevauchait déjà ; plus longue, seul ce qui dépasse pousse', () {
      void jour([int? long]) {
        store.tasks
          ..clear()
          ..addAll([
            revient('Impro', meta: {'heure': 900}),
            revient('Maxime', meta: {'jours': [autre], 'duree': ?long}),
            revient('Montage', meta: {'heure': 960}),
            revient('Lecture', meta: {'heure': 1020, 'duree': 150}),
          ]);
        store.schedule = Schedule(events: [
          {'id': 'g', 'date': auj, 'start': 870, 'duree': 45, 'label': '🎭 Répétition'},
          {'id': 'z', 'date': auj, 'start': 1140, 'duree': 60, 'label': '🎭 Spectacle'},
        ]);
      }

      Map<String, int?> debuts() => {for (final x in store.journee()) x.nom: x.debut};
      jour();
      final avant = fige(), m = echange('Impro', 'Maxime');
      expect(debuts(), {'Répétition': 870, 'Maxime': 900, 'Montage': 960, 'Lecture': 1020, 'Spectacle': 1140});
      expect((m.heure, m.suite.length), (900, 0));
      m.undo();
      expect(fige(), avant);
      expect(echange('Impro', 'Montage').suite, [('Impro', 960)]);
      expect(debuts(), {'Répétition': 870, 'Montage': 900, 'Impro': 960, 'Lecture': 1020, 'Spectacle': 1140});
      jour(90);
      echange('Impro', 'Maxime');
      expect(debuts(), {'Répétition': 870, 'Maxime': 900, 'Montage': 990, 'Spectacle': 1140, 'Lecture': 1200});
    });

    test('échanger avec la musculation : un jour où elle n\'est pas, son créneau à elle ne bouge pas', () {
      store.tasks.add(revient('Impro', meta: {'heure': 900, 'duree': 90}));
      store.schedule.blocks.add(Block(id: 'b', days: [autre], start: 540, end: 600, label: '🏋️ Musculation'));
      final avant = fige(), bloc = '${store.schedule.blocks.first.toJson()}', m = echange('Impro', 'Musculation');
      expect(lues(), [('Musculation', 900, 60)]);
      expect(lues(demain), [('Musculation', 540, 60), ('Impro', 900, 90)]);
      expect('${store.schedule.blocks.first.toJson()}', bloc);
      // Dans l'autre sens : elle laisse sa place, et reste les autres jours.
      final r = echange('Musculation', 'Impro');
      expect(lues(), [('Impro', 900, 90)]);
      r.undo();
      expect(lues(), [('Musculation', 900, 60)]);
      m.undo();
      expect(fige(), avant);
    });

    // ---- Le « + » de Today : tout ce qui existe ----
    Task faceCam([Map<String, dynamic> plus = const {}]) => Task(title: 'Face cam', domain: 'Contenu', source: 'essai', meta: {
          'type': 'video', 'formatIdees': 'face', 'compte': 'vidéos',
          'idees': [for (final x in ['Un', 'Deux', 'Trois']) {'texte': x, 'etat': 'reserve'}],
          ...plus,
        });
    List<String> existe() => [
          for (final y in remplacants(store.journee(), null, DateTime.now(), taches: store.tasks, agenda: store.schedule)) y.nom
        ];

    test('ce qui se refait d\'abord, face cam comprise, puis les activités, puis le To do', () {
      store.tasks.addAll([
        Task(title: 'Compta', domain: 'Personnel', source: 'essai', priority: 0),
        revient('Story', meta: {'heure': 690}),
        revient('Maxime', meta: {'jours': [autre]}),
        faceCam(),
      ]);
      store.schedule.blocks.add(Block(id: 'b', days: [autre], start: 540, end: 600, label: '🏋️ Musculation'));
      expect(existe(), ['Story', 'Maxime', 'Face cam', 'Musculation', 'Compta']);
      store.toggleDone(store.tasks[1]); // faite aujourd'hui : rien à y remettre
      expect(existe(), isNot(contains('Story')));
    });

    test('la face cam faite hier se reprend avec ses idées, et « Annuler » la rend comme elle était', () {
      final hier = ymd(DateTime.now().subtract(const Duration(days: 1)));
      final t = faceCam({'faits': [hier], 'nombres': {hier: 2}})
        ..status = 'done'
        ..doneAt = dateOf(hier).millisecondsSinceEpoch;
      store.tasks.add(t);
      expect(existe(), ['Face cam']);
      final avant = jsonEncode(t.toJson()..remove('updatedAt')), points = store.deliveries(t).toList();
      final m = store.prevoirA(t, DateTime.now(), 900, themes: ['Un', 'Trois']);
      expect([t.status, t.pickedOn, ...t.themesPoses(DateTime.now())], ['todo', auj, 'Un', 'Trois']);
      expect(lues(), [('Face cam', 900, 60)]);
      expect(store.deliveries(t).toList(), points); // ce qui est fait reste compté
      m.undo();
      expect(jsonEncode(t.toJson()..remove('updatedAt')), avant);
      // Faite aujourd'hui, ou sans idée en réserve, elle n'est plus proposée.
      store.setCount(t, 1);
      expect(existe(), isEmpty);
    });

    test('la musculation ajoutée aujourd\'hui : ses autres jours ne bougent pas, et « Annuler » l\'enlève', () {
      store.schedule.blocks.add(Block(id: 'b', days: [autre], start: 540, end: 600, label: '🏋️ Musculation'));
      final y = remplacants(store.journee(), null, DateTime.now(), taches: store.tasks, agenda: store.schedule).single;
      final m = store.ajouterBloc(y, DateTime.now(), 1020, duree: 90);
      expect(lues(), [('Musculation', 1020, 90)]);
      expect(lues(demain), [('Musculation', 540, 60)]);
      m.undo();
      expect(lues(), isEmpty);
      expect(lues(demain), [('Musculation', 540, 60)]);
    });

    test('l\'heure de l\'autre est déjà passée : elle prend la place, rien ne part ce matin', () {
      store.tasks.addAll([
        revient('Impro', meta: {'heure': 900, 'duree': 90}),
        revient('Story', meta: {'heure': 540, 'duree': 30}),
      ]);
      store.schedule.blocks.add(Block(id: 'b', days: [sem], start: 480, end: 540, label: '🏋️ Musculation'));
      final avant = fige();
      for (final (nom, reste, long) in [('Musculation', ('Story', 540, 30), 60), ('Story', ('Musculation', 480, 60), 30)]) {
        final m = echange('Impro', nom, 10);
        expect(lues(), [reste, (nom, 900, long)]);
        expect(m.heure, 900);
        m.undo();
        expect(fige(), avant);
      }
      // À 8 h 30, elle n'est pas finie : les deux échangent leur heure.
      echange('Impro', 'Musculation');
      expect((ligne('Impro').debut, ligne('Musculation').debut), (480, 900));
    });

    test('une tâche à faire une fois retourne dans To do ; une date s\'en va, et revient', () {
      final virement = Task(title: 'Virement', domain: 'Personnel', pickedOn: auj, meta: {'heures': {auj: 600}});
      final dossier = Task(title: 'Dossier', domain: 'Personnel');
      store.tasks.addAll([virement, dossier]);
      store.schedule.events.add({'id': 'a', 'date': auj, 'start': 840, 'label': 'Tri'});
      final avant = fige(), un = echange('Virement', 'Dossier');
      expect((virement.pickedOn, dossier.pickedOn), (null, auj));
      expect(lues(), [('Dossier', 600, 60), ('Tri', 840, 60)]);
      final deux = echange('Tri', 'Virement');
      expect(lues(), [('Dossier', 600, 60), ('Virement', 840, 60)]);
      deux.undo();
      un.undo();
      expect(fige(), avant);
    });

    test('sans heure, elle laisse sa place ; l\'autre prend la première libre', () {
      store.tasks.addAll([
        revient('Impro'),
        revient('Maxime', meta: {'jours': [autre]}),
        revient('Montage', meta: {'heure': 600}),
      ]);
      final avant = fige();
      // « Montage » a déjà sa place.
      expect((ligne('Impro').debut, [for (final y in choix(ligne('Impro'))) y.nom].join()), (null, 'Maxime'));
      final m = echange('Impro', 'Maxime');
      expect([for (final x in store.journee()) x.nom], isNot(contains('Impro')));
      expect((ligne('Maxime').debut, m.heure > 0), (m.heure, true));
      m.undo();
      expect(fige(), avant);
    });

    test('ce qu\'on propose : ce qui revient, la musculation, puis le To do ; ni soi, ni le fait, ni un rendez-vous', () {
      Block b(String id, String label, [String week = '*']) =>
          Block(id: id, week: week, days: [autre], start: 1080, end: 1140, label: label);
      store.tasks.addAll([
        revient('Impro', meta: {'heure': 900}),
        revient('Maxime · Short', meta: {'jours': [autre]}),
        revient('Compliment')..priority = 1,
        revient('Aperçu', meta: {'apercuIdees': true}),
        Task(title: 'Dossier', domain: 'Personnel'),
        Task(title: 'Fini', domain: 'Personnel')..status = 'done',
        Task(title: 'Parti', domain: 'Personnel')..deleted = true,
      ]);
      store.schedule.blocks.addAll([
        b('a', '🏋️ Musculation', 'a'),
        b('c', '🏋️ Musculation', 'b'),
        b('d', 'Maximes + deux mots'),
        b('e', '🎭 Répétition Destiny'),
      ]);
      expect([for (final y in choix(ligne('Impro'))) y.nom], ['Compliment', 'Maxime · Short', 'Musculation', 'Dossier']);
      // Le bloc mis un autre jour y reste : c'est celui de l'autre semaine qui vient.
      final sien = store.schedule.weekOf(DateTime.now()) == 'a' ? 'a' : 'c';
      final x = pour(ligne('Impro'), 'Musculation');
      expect(x.bloc!.block.id, sien);
      store.move(x.bloc!, dem, 600);
      expect(pour(ligne('Impro'), 'Musculation').bloc!.block.id, sien == 'a' ? 'c' : 'a');
    });

    test('ce qui laisse sa place : ni un appel, ni une échéance du jour, ni un rendez-vous, ni un rappel, ni le fait', () {
      store.tasks.addAll([
        revient('Impro', meta: {'heure': 900}),
        Task(title: 'Appeler', domain: 'Personnel', call: true, pickedOn: auj),
        Task(title: 'Impôts', domain: 'Personnel', meta: {'avant': auj}),
        Task(title: 'Virement', domain: 'Personnel', pickedOn: auj),
      ]);
      store.schedule.events.addAll([
        {'id': 'a', 'date': auj, 'start': 540, 'label': 'Tri'},
        {'id': 'b', 'date': auj, 'start': 1140, 'label': '🎭 Répétition Destiny'},
        {'id': 'r', 'date': auj, 'start': 600, 'label': 'Loyer', 'rappel': true, 'done': false},
      ]);
      expect({for (final x in store.journee()) x.nom: echangeable(x, DateTime.now())}, {
        'Impro': true, 'Appeler': false, 'Impôts': false, 'Virement': true, 'Tri': true, 'Répétition Destiny': false, 'Loyer': false,
      });
      store.toggleDone(store.tasks.first);
      expect(echangeable(ligne('Impro'), DateTime.now()), isFalse);
    });
  });
}
