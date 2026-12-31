// La journée heure par heure : une seule liste, pas de doublon avec l'agenda, le compte des huit heures,
// et une journée qui se décale.
import 'package:bim/heures.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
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
  });
}
