// La corbeille d'une tâche ouverte : pas aujourd'hui, ou plus du tout.
import 'dart:io';

import 'package:bim/corbeille.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
import 'package:bim/tout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final today = ymd(now);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);

  // Les vraies lettres : la police d'essai est trop large pour juger de ce qui tient sur une ligne.
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(File('$dir/Roboto-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
    store.schedule.events.clear();
  });

  Task add(String title, {Map<String, dynamic>? meta, String? pickedOn, bool call = false}) {
    final t = Task(
        title: title, domain: 'Contenu', priority: 0, source: 'essai', pickedOn: pickedOn, call: call, meta: meta ?? {});
    store.tasks.add(t);
    return t;
  }

  Task daily(String title, [Map<String, dynamic> more = const {}]) => add(title, meta: {
        'type': 'maxime', 'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'depuis': '2026-01-01', ...more,
      });

  List<String> names([DateTime? d]) => [for (final t in store.todayTasks(d)) t.title];

  test('pas aujourd\'hui : elle saute ce jour, revient demain, et ne compte pas comme ratée', () {
    final t = daily('Maxime');
    final (due, _, _, _) = store.record(t, now, tomorrow);
    final undo = store.skipToday(t);
    expect(names(), isEmpty);
    expect(names(tomorrow), ['Maxime']);
    expect(ymd(store.nextDue(t)!), ymd(tomorrow));
    final (left, _, _, missed) = store.record(t, now, tomorrow);
    expect((due, left, missed), (1, 0, 0));
    undo();
    expect(names(), ['Maxime']);
    expect(t.meta.containsKey('sauf'), isFalse);
  });

  test('un jour passé sauté ne se lit pas « raté » dans l\'historique', () {
    final before = DateTime(now.year, now.month, now.day - 1);
    final t = daily('Maxime');
    expect(store.history(from: before, to: before).where((d) => !d.kept), hasLength(1));
    t.meta['sauf'] = [ymd(before)];
    expect(store.history(from: before, to: before), isEmpty);
    // Faite quand même, et notée après coup : elle compte.
    store.toggleDone(t, before);
    expect(store.history(from: before, to: before).single.kept, isTrue);
  });

  test('commencée puis remise à demain : elle quitte Today, ce qui est fait reste compté', () {
    final t = daily('Vidéos', {'type': 'video', 'compte': 'vidéos', 'cible': 3});
    store.setCount(t, 1);
    if (store.isDone(t)) return; // rien à sauter
    store.skipToday(t);
    expect(names(), isEmpty);
    expect(t.countOn(now), 1);
  });

  test('un thème choisi après coup pour ce jour la fait revenir', () {
    final t = daily('Maxime');
    store.skipToday(t);
    t.prevoir(now, ['Courage']);
    expect(names(), ['Maxime']);
  });

  test('une tâche du jour retourne dans To do ; un appel ne peut que se supprimer', () {
    final t = add('Virement', pickedOn: today);
    final c = add('Appeler', call: true, pickedOn: today);
    expect((store.canSkip(t), store.canSkip(c), store.canSkip(add('Domaine'))), (true, false, false));
    final undo = store.skipToday(t);
    expect((t.pickedToday, Store.stays(t)), (false, true));
    undo();
    expect(t.pickedToday, isTrue);
  });

  Future<void> show(WidgetTester tester, Task t, double width) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(child: TaskLine(t, showPrio: true, onDone: () {})))));
  }

  for (final width in [340.0, 411.0]) {
    testWidgets('la corbeille n\'est là qu\'ouverte, et demande avant, à $width px', (tester) async {
      final t = daily('Micro-trottoir, une question assez longue pour deux lignes', {'compte': 'approches', 'cible': 6});
      await show(tester, t, width);
      expect(find.byType(TaskBin), findsNothing);
      await tester.tap(find.textContaining('Micro-trottoir'));
      await tester.pumpAndSettle();
      // Refermer d'un appui au même endroit ne supprime rien.
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      expect(t.deleted, isFalse);
      await tester.tap(find.text('Pas aujourd\'hui'));
      await tester.pumpAndSettle();
      expect((t.deleted, t.skippedOn(now)), (false, true));
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(t.skipped, isEmpty);
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer pour de bon'));
      await tester.pumpAndSettle();
      expect(t.deleted, isTrue);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(t.deleted, isFalse);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('dans To do, il ne reste que « Supprimer »', (tester) async {
    await show(tester, add('Domaine'), 411);
    await tester.tap(find.text('Domaine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Pas aujourd\'hui'), findsNothing);
    expect(find.text('Supprimer'), findsOneWidget);
  });
}
