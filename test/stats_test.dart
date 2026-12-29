import 'package:bim/kpi.dart';
import 'package:bim/models.dart';
import 'package:bim/stats.dart';
import 'package:bim/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les statistiques : les mêmes cas qu'au bureau (bureau/stats.test.mjs).
void main() {
  final lundi = Schedule.mondayOf(DateTime.now()); // la semaine en cours
  DateTime jour(int semaines, int j) => DateTime(lundi.year, lundi.month, lundi.day + 7 * semaines + j);
  int midi(DateTime d) => DateTime(d.year, d.month, d.day, 12).millisecondsSinceEpoch;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.schedule = Schedule.fromJson({
      'anchor': ymd(jour(-1, 0)), // la semaine dernière, avec les enfants
      'nameA': 'Avec enfants',
      'nameB': 'Sans enfants',
    });
  });

  Task faite(String titre, DateTime d, {String cat = 'Personnel', String type = '', int? points}) => Task(
      title: titre,
      domain: cat,
      status: 'done',
      createdAt: midi(d),
      meta: {if (type.isNotEmpty) 'type': type, 'points': ?points})
    ..doneAt = midi(d);
  Task revient(String titre, List<int> jours, DateTime depuis, List<DateTime> faits, {String cat = 'Contenu'}) =>
      Task(title: titre, domain: cat, createdAt: midi(depuis), meta: {
        'repete': 'jours',
        'jours': jours,
        'depuis': ymd(depuis),
        'faits': [for (final d in faits) ymd(d)],
      });
  void pose(List<Task> l) => store.tasks
    ..clear()
    ..addAll(l);

  test('elle s’ouvre sur la semaine en cours, puis remonte le temps', () {
    pose([
      faite('Ranger', jour(-3, 2)),
      faite('Drague', jour(-1, 1), type: 'drague', points: 5),
      faite('Trier', jour(0, 0)),
    ]);
    final s = Stats();
    expect(s.pick()!.from, jour(0, 0));
    expect(s.pick()!.running, isTrue);
    expect(s.weeks().map((w) => w.from), [for (var i = -3; i <= 0; i++) jour(i, 0)]);
    expect([for (final w in s.weeks()) s.ago(w)], [3, 2, 1, 0]);
    final last = s.pick(at: jour(-1, 0))!;
    expect(s.points(last), 5);
    expect(s.byFamily(last), {'drague': 5});
    // Plus loin que cette semaine, on y revient.
    expect(s.pick(at: jour(4, 0))!.from, jour(0, 0));
    // Rien de compté encore : elle s'ouvre quand même.
    pose([]);
    expect(Stats().pick()!.from, jour(0, 0));
  });

  test('une semaine en cours se compare au même jour, deux semaines finies en entier', () {
    final n = DateTime.now().weekday; // lundi 1, dimanche 7
    pose([
      for (var j = 0; j < 7; j++) faite('Avant $j', jour(-1, j), points: 2),
      for (var j = 0; j < 7; j++) faite('Loin $j', jour(-2, j), points: 3),
      faite('Ce matin', jour(0, n - 1), points: 4),
    ]);
    final s = Stats();
    final f = s.fair(s.pick()!, s.pick(at: jour(-1, 0))!);
    expect(s.points(f.a), 4);
    expect(s.points(f.b), 2 * n);
    expect(f.days, n == 7 ? null : n);
    final g = s.fair(s.pick(at: jour(-1, 0))!, s.pick(at: jour(-2, 0))!);
    expect((s.points(g.a), s.points(g.b), g.days), (14, 21, null));
    // Moyenne et record : les semaines finies, jamais celle en cours.
    expect(s.level(s.kidsOn(jour(0, 0)) ? 'avec' : 'sans'), (avg: 21, best: 21));
  });

  test('celle d’en face : la semaine choisie, sinon la voisine, jamais la même', () {
    pose([for (var i = 0; i <= 3; i++) faite('Tâche $i', jour(-i, 0))]);
    final s = Stats();
    expect(s.rival(s.pick()!, at: jour(-3, 0))!.from, jour(-3, 0));
    expect(s.rival(s.pick()!)!.from, jour(-1, 0));
    expect(s.rival(s.pick(at: jour(-3, 0))!, at: jour(-3, 0))!.from, jour(-2, 0));
    pose([faite('Seule', jour(0, 0))]);
    expect(Stats().rival(Stats().pick()!), isNull);
  });

  test('la santé : les jours suivis seulement, et aujourd’hui une fois rempli', () {
    pose([faite('Ancienne', jour(-2, 0))]);
    addTearDown(() => store.schedule.events.removeWhere((e) => e['sante'] != null));
    Map<String, dynamic> jourSante(DateTime d, Map<String, bool> m) =>
        {'id': 'sante-${ymd(d)}', 'date': '', 'start': 0, 'label': '', 'rappel': true, 'done': true, 'sante': ymd(d), ...m};
    store.schedule.events.addAll([
      jourSante(jour(-1, 2), {'p': true, 'p2': true, 'm': true}),
      jourSante(jour(-1, 4), {'p': true}),
    ]);
    final s = Stats();
    final h = s.health(s.pick(at: jour(-1, 0))!);
    expect(h.days['p'], [null, null, 2, 0, 1, 0, 0]); // suivie à partir du mercredi
    expect((h.held('p'), h.held('m'), h.held('r'), h.due), (2, 1, 0, 5)); // tenu dès la première coche
    expect(s.health(s.pick(at: jour(-2, 0))!).due, 0);
    final n = DateTime.now().weekday;
    expect(s.healthDays(s.pick()!), n - 1);
    store.schedule.events.add(jourSante(jour(0, n - 1), {'l': true}));
    expect(Stats().healthDays(s.pick()!), n);
    expect(Stats().health(s.pick()!).held('l'), 1);
  });

  test('les semaines avec et sans les enfants se filtrent et se comparent entre elles', () {
    pose([
      for (var i = 1; i <= 4; i++) faite('Tâche $i', jour(-i, 1), points: i),
    ]);
    final s = Stats();
    expect(s.weeks('avec').map((w) => w.from), [jour(-3, 0), jour(-1, 0)]);
    expect(s.weeks('sans').map((w) => w.from), [jour(-4, 0), jour(-2, 0), jour(0, 0)]);
    expect(s.pick(sort: 'sans')!.from, jour(0, 0));
    expect(s.pick(sort: 'avec')!.from, jour(-1, 0)); // cette semaine n'en est pas : la dernière
    final last = s.pick(at: jour(-1, 0))!;
    final r = s.refs(last);
    expect((r.before!.from, r.same!.from), (jour(-2, 0), jour(-3, 0)));
    // Filtrée, une semaine ne se compare plus qu'à la même sorte.
    expect(s.refs(last, 'avec').before, isNull);
    expect(s.level('avec'), (avg: 2, best: 3));
    expect(s.refs(s.weeks().first), (before: null, same: null));
  });

  test('fait ou pas : seulement ce qui était attendu, et une installation ne compte pas', () {
    pose([
      revient('Story du jour', [1, 2, 3, 4, 5, 6, 7], jour(-1, 2), [jour(-1, 2), jour(-1, 4)]),
      faite('Vérifier le montage', jour(-1, 3), cat: 'Contenu'),
      faite('Installer Bim', jour(-1, 3)),
    ]);
    final s = Stats();
    final last = s.pick(at: jour(-1, 0))!;
    final t = s.tally(last);
    expect((t.full, t.part, t.missed, t.all), (3, 0, 3, 6));
    expect(t.byCat, {'Contenu': 3});
    expect(t.once.single.task.title, 'Vérifier le montage');
    final r = t.rituals.single;
    expect((r.held, r.due), (2, 5));
    expect(r.days[ymd(jour(-1, 3))], 'missed');
    expect(r.days[ymd(jour(-1, 1))], isNull);
    // Un seul genre à la fois.
    expect(s.tally(last, family: 'montage').all, 1);
    expect(s.tally(last, family: 'video').missed, 3);
  });

  test('chaque tâche a son genre', () {
    Task t(String titre, String cat, [String type = '']) =>
        Task(title: titre, domain: cat, meta: {if (type.isNotEmpty) 'type': type});
    expect({
      for (final x in [
        t('Micro-trottoir du jour', 'Contenu', 'micro'),
        t('Story + prospects', 'Contenu', 'video'),
        t('Impro de rue · Vlog', 'Contenu', 'video'),
        t('Impro du mardi', 'Destiny'),
        t('Promo Destiny', 'Contenu'),
        t('Trier la sortie', 'Contenu'),
        t('Relance pro', 'Mission'),
        t('Compliment', 'Mission', 'drague'),
        t('Étendre le linge', 'Personnel'),
      ])
        x.title: familyOf(x)
    }, {
      'Micro-trottoir du jour': 'micro',
      'Story + prospects': 'video',
      'Impro de rue · Vlog': 'video',
      'Impro du mardi': 'destiny',
      'Promo Destiny': 'destiny',
      'Trier la sortie': 'montage',
      'Relance pro': 'mission',
      'Compliment': 'drague',
      'Étendre le linge': 'reste',
    });
  });

  test('un mois est celui de la semaine regardée, et se partage entre les deux sortes', () {
    pose([for (var i = 1; i <= 9; i++) faite('Tâche $i', jour(-i, 1), points: 2)]);
    final s = Stats();
    final m = s.pick(month: true, at: jour(-5, 0))!;
    final jeudi = jour(-5, 3);
    expect(m.from, DateTime(jeudi.year, jeudi.month));
    final (sans, avec) = s.bySort(m);
    expect(sans + avec, s.points(m));
    expect(s.byDay(m).length, DateTime(jeudi.year, jeudi.month + 1, 0).day);
    // Revenir aux semaines ramène dans ce mois-là.
    final a = Stats.anchor(m);
    expect((a.weekday, a.add(const Duration(days: 3, hours: 2)).month), (1, jeudi.month));
  });

  testWidgets('la page : filtres, genre touché, jour, tâches dépliées', (t) async {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    pose([
      revient('Story du jour', [1, 2, 3, 4, 5, 6, 7], jour(-1, 0), [jour(-1, 0), jour(-1, 1)]),
      faite('Aborder', jour(-1, 1), type: 'drague', points: 7),
      faite('Ranger', jour(-2, 1), points: 4),
    ]);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: KpiPage())));
    await t.pumpAndSettle();
    expect(find.text('Cette semaine'), findsOneWidget);
    expect(
        t.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right_rounded), matching: find.byType(IconButton))).onPressed,
        isNull);
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.pumpAndSettle();
    expect(find.text('Semaine dernière'), findsOneWidget);
    expect(find.text('9'), findsOneWidget); // 2 stories et 7 points de drague
    expect(find.text('Pas faites'), findsOneWidget);
    expect(find.text('38 %'), findsOneWidget); // 3 faites sur 8
    expect(find.text('Santé'), findsOneWidget);

    await t.tap(find.text('Drague de rue'));
    await t.pumpAndSettle();
    expect(find.text('Story du jour'), findsNothing); // toute la page suit
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await t.tap(find.text('1 autre tâche faite'));
    await t.pumpAndSettle();
    expect(find.text('Aborder'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(find.text('Story du jour'), findsOneWidget);

    // La semaine d'avant, puis retour.
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.pumpAndSettle();
    expect(find.textContaining('Il y a 2 semaines'), findsOneWidget);
    expect(find.text('pas suivi'), findsOneWidget); // rien n'était attendu : pas de pourcentage
    expect(find.textContaining(' %'), findsNothing);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    expect(find.text('Semaine dernière'), findsOneWidget);

    await t.tap(find.text('Mois'));
    await t.pumpAndSettle();
    expect(find.text('Mois après mois'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('comparer : deux semaines face à face, sans jamais tomber deux fois sur la même', (t) async {
    t.view.physicalSize = const Size(360, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => store.schedule.events.removeWhere((e) => e['sante'] != null));
    pose([
      revient('Story du jour', [1, 2, 3, 4, 5, 6, 7], jour(-3, 0), [jour(-1, 0), jour(-2, 0)]),
      faite('Aborder', jour(-1, 1), type: 'drague', points: 7),
      faite('Ranger', jour(-2, 1), points: 4),
      faite('Trier', jour(-3, 1), points: 2),
    ]);
    store.schedule.events.add({'id': 'sante-x', 'date': '', 'start': 0, 'label': '', 'sante': ymd(jour(-3, 0)), 'p': true});
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: KpiPage())));
    await t.pumpAndSettle();
    await t.tap(find.text('Comparer'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(Donut), findsNWidgets(4));
    expect(find.text('Genre par genre'), findsOneWidget);
    expect(find.text('Santé physique'), findsOneWidget);
    // En face, d'office : la dernière semaine de la même sorte, ici il y a deux semaines.
    expect(find.text('Il y a 2 semaines'), findsWidgets);
    // Celle de gauche recule : la semaine dernière, puis saute celle d'en face.
    await t.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await t.pumpAndSettle();
    expect(find.text('Semaine dernière'), findsWidgets);
    expect(find.text('+3'), findsWidgets); // 8 points contre 5
    await t.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await t.pumpAndSettle();
    expect(find.text('Il y a 3 semaines'), findsWidgets);
    // Celle de droite se choisit aussi dans la liste.
    await t.tap(find.byIcon(Icons.expand_more_rounded).at(1));
    await t.pumpAndSettle();
    await t.tap(find.byType(PopupMenuItem<Span>).first);
    await t.pumpAndSettle();
    expect(find.text('Cette semaine'), findsWidgets);
    // Un jour touché dit les deux ; un genre filtre tout ; et on en ressort.
    await t.tap(find.byType(Columns));
    await t.pumpAndSettle();
    expect(find.textContaining(' contre ', findRichText: true), findsOneWidget);
    await t.tap(find.text('Mois'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('Semaine'));
    await t.tap(find.text('Comparer'));
    await t.pumpAndSettle();
    expect(find.text('Semaine après semaine'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });
}
