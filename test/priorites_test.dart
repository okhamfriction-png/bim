import 'dart:convert';

import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:bim/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Les essais se croient sur Android : pas de notifications à poser ici.
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({
      'widgetPrios': ['0', '1', '2', '3', '4'], // l'ancien réglage ne compte plus
    });
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    store.tasks.clear();
  });

  Task add(String title, int priority, {Map<String, dynamic> meta = const {}, String? pickedOn}) {
    final t = Task(title: title, domain: 'Personnel', priority: priority, meta: {...meta}, pickedOn: pickedOn);
    store.add(t);
    return t;
  }

  List<String> later() => [for (final t in store.todayTasks()) if (Store.stays(t)) t.title];

  test('une ancienne P4 se lit en P3, sans être réécrite', () {
    for (final (p, seen) in [(0, 0), (1, 1), (2, 2), (3, 3), (4, 3)]) {
      final t = Task.fromJson({'id': 'x$p', 'title': 'T', 'priority': p});
      expect((t.prio, t.toJson()['priority']), (seen, p));
    }
  });

  test('To do se range par priorité, les dates d\'abord dans chacune', () {
    final soon = ymd(DateTime.now().add(const Duration(days: 9)));
    add('P2 datée', 2, meta: {'avant': soon});
    add('P1', 1);
    add('Vieille P4', 4);
    add('P0', 0);
    add('P0 datée', 0, meta: {'avant': soon});
    add('P2', 2);
    add('P3', 3);
    expect(later(), ['P0 datée', 'P0', 'P1', 'P2 datée', 'P2', 'P3', 'Vieille P4']);
  });

  test('changer la priorité déplace la tâche, et se défait', () {
    add('A', 0);
    final b = add('B', 2);
    store.setPrio(b, 0);
    expect(b.prio, 0);
    expect(later(), ['A', 'B']);
    store.setPrio(b, 2);
    expect(b.prio, 2);
  });

  test('le filtre montre P0 au départ, et garde ce qu\'on coche', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(store.shownPrios, {0});
    store.togglePrio(2);
    expect(store.shownPrios, {0, 2});
    expect(prefs.getStringList('todoPrios'), ['0', '2']);
    store.togglePrio(0);
    store.togglePrio(2);
    expect(store.shownPrios, isEmpty); // tout décocher se peut : l'écran le dit
    store.showAllPrios(true);
    expect((store.shownPrios.length, prefs.getStringList('todoPrios')!.length), (4, 4));
    store.showAllPrios(false);
    expect(store.shownPrios, isEmpty);
    store.togglePrio(0);
  });

  test('les priorités se disent dans l\'ordre', () {
    expect([prioList({0}), prioList({2, 1}), prioList({3, 0, 1})], ['P0', 'P1 et P2', 'P0, P1 et P3']);
  });

  testWidgets('Today à 375 px montre les P0, puis les P1 sur demande', (tester) async {
    tester.view.physicalSize = const Size(1125, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 6; i++) {
      add('Action $i', i < 2 ? 0 : 1, meta: {'repete': 'jours', 'jours': [DateTime.now().weekday]});
    }
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ToutScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Action 0'), findsOneWidget);
    expect(find.text('Action 1'), findsOneWidget);
    expect(find.text('Action 2'), findsNothing);
    expect(find.textContaining('💡 Idées'), findsNothing);
    expect(find.byTooltip('Idées'), findsOneWidget);
    expect(find.byTooltip('Filtrer Today'), findsOneWidget);
    expect(find.byTooltip('Filtrer par priorité'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'P0'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Tout'), findsNothing);
    await tester.tap(find.byTooltip('Filtrer Today'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxMenuButton), findsNWidgets(6));
    await tester.tap(find.byType(CheckboxMenuButton).at(1));
    await tester.pumpAndSettle();
    for (var i = 2; i < 6; i++) {
      expect(find.text('Action $i'), findsOneWidget);
    }
    expect(store.shownPrios, {0});
    await tester.tap(find.byType(CheckboxMenuButton).at(5));
    await tester.pumpAndSettle();
    expect(find.text('Action 0'), findsNothing);
    await tester.tap(find.byType(CheckboxMenuButton).at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxMenuButton).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Action 2'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('dans To do, les cases du filtre choisissent ce qui se voit', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    add('Tâche urgente', 0);
    add('Tâche lointaine', 3);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ToutScreen())));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tâche urgente'), findsOneWidget);
    expect(find.text('Tâche lointaine'), findsNothing);

    await tester.tap(find.byTooltip('Filtrer par priorité'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxMenuButton), findsNWidgets(4));
    await tester.tap(find.byType(CheckboxMenuButton).at(3));
    await tester.pumpAndSettle();
    expect(find.text('Tâche lointaine'), findsOneWidget);
    // Le menu est resté ouvert : on décoche P0 dans la foulée.
    await tester.tap(find.byType(CheckboxMenuButton).at(0));
    await tester.pumpAndSettle();
    expect(find.text('Tâche urgente'), findsNothing);
    // Tout ou rien, en haut du menu.
    await tester.tap(find.text('Aucun'));
    await tester.pumpAndSettle();
    expect(find.text('Coche une priorité dans le filtre.'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Tout'));
    await tester.pumpAndSettle();
    expect([find.text('Tâche urgente').evaluate().length, find.text('Tâche lointaine').evaluate().length], [1, 1]);
    // Un appui à côté referme le menu, et ne replie pas la boîte qui se trouve dessous.
    await tester.tapAt(tester.getCenter(find.text('To do')));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxMenuButton), findsNothing);
    expect(find.text('Tâche lointaine'), findsOneWidget);
    store.showAllPrios(false);
    store.togglePrio(0);
    await tester.pump(const Duration(seconds: 5));
    debugDefaultTargetPlatformOverride = null; // à rendre avant la fin d'un essai d'écran
  });

  test('le widget reçoit la priorité lue, et ne montre que P0 du To do', () async {
    add('Vieille P4', 4);
    add('Aujourd\'hui', 2, pickedOn: ymd(DateTime.now()));
    store.setTodayFilter({0, 1, 2}, {0, 1});
    await store.feedWidget();
    final prefs = await SharedPreferences.getInstance();
    final l = jsonDecode(prefs.getString('widget')!)['tasks'] as List;
    expect([for (final t in l) (t['t'], t['p'], t['stay'] == true)],
        [('Aujourd\'hui', 2, false), ('Vieille P4', 3, true)]);
    expect(store.widgetPrios, {0});
  });
}
