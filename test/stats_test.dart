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

  test('elle s’ouvre sur la semaine dernière, jamais sur celle en cours', () {
    pose([
      faite('Ranger', jour(-3, 2)),
      faite('Drague', jour(-1, 1), type: 'drague', points: 5),
      faite('Trier', jour(0, 0)),
    ]);
    final s = Stats();
    expect(s.pick()!.from, jour(-1, 0));
    expect(s.weeks().map((w) => w.from), [jour(-3, 0), jour(-2, 0), jour(-1, 0)]);
    expect(s.points(s.pick()!), 5);
    expect(s.byFamily(s.pick()!), {'drague': 5});
    // Plus loin que la semaine dernière, on y revient.
    expect(s.pick(at: jour(4, 0))!.from, jour(-1, 0));
  });

  test('les semaines avec et sans les enfants se filtrent et se comparent entre elles', () {
    pose([
      for (var i = 1; i <= 4; i++) faite('Tâche $i', jour(-i, 1), points: i),
    ]);
    final s = Stats();
    expect(s.weeks('avec').map((w) => w.from), [jour(-3, 0), jour(-1, 0)]);
    expect(s.weeks('sans').map((w) => w.from), [jour(-4, 0), jour(-2, 0)]);
    expect(s.pick(sort: 'sans')!.from, jour(-2, 0));
    final r = s.refs(s.pick()!);
    expect((r.before!.from, r.same!.from), (jour(-2, 0), jour(-3, 0)));
    // Filtrée, une semaine ne se compare plus qu'à la même sorte.
    expect(s.refs(s.pick()!, 'avec').before, isNull);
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
    final t = s.tally(s.pick()!);
    expect((t.full, t.part, t.missed, t.all), (3, 0, 3, 6));
    expect(t.byCat, {'Contenu': 3});
    expect(t.once.single.task.title, 'Vérifier le montage');
    final r = t.rituals.single;
    expect((r.held, r.due), (2, 5));
    expect(r.days[ymd(jour(-1, 3))], 'missed');
    expect(r.days[ymd(jour(-1, 1))], isNull);
    // Un seul genre à la fois.
    expect(s.tally(s.pick()!, family: 'montage').all, 1);
    expect(s.tally(s.pick()!, family: 'video').missed, 3);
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
    expect(find.textContaining('Semaine dernière'), findsOneWidget);
    expect(find.text('9'), findsOneWidget); // 2 stories et 7 points de drague
    expect(find.text('Pas faites'), findsOneWidget);
    expect(find.text('38 %'), findsOneWidget); // 3 faites sur 8
    expect(find.textContaining('Santé'), findsNothing);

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

    // La semaine d'avant, puis retour : la flèche s'arrête à la semaine dernière.
    await t.tap(find.byIcon(Icons.chevron_left_rounded));
    await t.pumpAndSettle();
    expect(find.textContaining('Il y a 2 semaines'), findsOneWidget);
    expect(find.text('pas suivi'), findsOneWidget); // rien n'était attendu : pas de pourcentage
    expect(find.textContaining(' %'), findsNothing);
    await t.tap(find.byIcon(Icons.chevron_right_rounded));
    await t.pumpAndSettle();
    expect(find.textContaining('Semaine dernière'), findsOneWidget);
    expect(
        t.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_right_rounded), matching: find.byType(IconButton))).onPressed,
        isNull);

    await t.tap(find.text('Mois'));
    await t.pumpAndSettle();
    expect(find.text('Mois après mois'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3));
  });
}
