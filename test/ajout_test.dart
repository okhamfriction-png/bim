// Le « + » de chaque bloc ajoute là où il est, et le widget ne montre que l'essentiel.
import 'dart:convert';
import 'dart:io';

import 'package:bim/ajout.dart';
import 'package:bim/avenir.dart';
import 'package:bim/main.dart';
import 'package:bim/models.dart';
import 'package:bim/rappels.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:bim/ui.dart';
import 'package:bim/widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Task task(String title, {Map<String, dynamic>? meta, String? pickedOn}) => Task(
    title: title, domain: 'Contenu', priority: 0, source: 'essai', pickedOn: pickedOn, meta: meta ?? {});

Map<String, dynamic> daily([Map<String, dynamic> more = const {}]) => {
      'type': 'video',
      'repete': 'jours',
      'jours': [1, 2, 3, 4, 5, 6, 7],
      'depuis': '2026-01-01',
      ...more,
    };

/// Les vraies lettres : la police d'essai est trop large pour juger de ce qui tient sur une ligne.
Future<void> realFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
    roboto.addFont(File('$dir/Roboto-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await roboto.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(realFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
    store.schedule.events.clear();
  });

  Future<void> open(WidgetTester tester, {double width = 411}) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ToutScreen())));
    await tester.pump(const Duration(seconds: 1));
  }

  for (final width in [360.0, 411.0, 640.0]) {
    testWidgets('un « + » par bloc, tous sur la même colonne, à $width px', (tester) async {
      await open(tester, width: width);
      expect(find.byType(AddPlus), findsNWidgets(4));
      final x = {for (var i = 0; i < 4; i++) tester.getCenter(find.byType(AddPlus).at(i)).dx};
      expect(x.length, 1);
      // Le titre d'un bloc se lit en entier, même avec ses boutons.
      for (final t in ['Agenda du jour', 'Today', 'À venir', 'To do']) {
        final r = tester.renderObject<RenderBox>(find.text(t).first);
        expect(r.size.width, greaterThanOrEqualTo(r.getMaxIntrinsicWidth(double.infinity)), reason: t);
      }
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('le « + » de l\'agenda ajoute un rappel', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouveau rappel'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderSheet), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('le « + » de Today ajoute une tâche du jour, sans demander où', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle tâche · Today'), findsOneWidget);
    expect(find.byType(Segmented), findsNothing);
    expect(find.byType(PrioPicks), findsNothing);
    await tester.enterText(find.byType(TextField), 'virement théâtre');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    final t = store.tasks.single;
    expect((t.title, t.pickedOn, t.priority), ('Virement théâtre', ymd(DateTime.now()), 0));
    expect(Store.stays(t), isFalse);
    // Le bloc ne s'est pas refermé sous le doigt.
    expect(store.openSections.contains('plie-today'), isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('le « + » de To do ajoute à terme, avec sa priorité', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche à terme'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle tâche · To do'), findsOneWidget);
    expect(find.byType(Segmented), findsNothing);
    await tester.tap(find.descendant(of: find.byType(PrioPicks), matching: find.text('P1')));
    await tester.enterText(find.byType(TextField), 'ranger la cave');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    final t = store.tasks.single;
    expect((t.title, t.pickedOn, t.priority), ('Ranger la cave', null, 1));
    expect(Store.stays(t), isTrue);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('le « + » d\'À venir l\'ouvre si elle est refermée', (tester) async {
    store.toggleSection('plie-avenir');
    await open(tester);
    await tester.tap(find.byTooltip('Ajouter à ce jour'));
    await tester.pumpAndSettle();
    expect(store.openSections.contains('plie-avenir'), isFalse);
    expect(find.byType(AjoutJour), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  for (final (what, sheet) in [('rappel', ReminderSheet), ('tache', AddTaskSheet)]) {
    testWidgets('le « + » du widget ($what) ouvre la même saisie, une seule fois', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux; // pas de notifications Android ici
      const channel = MethodChannel('bim/widget');
      String? asked = what;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
        if (c.method != 'plus') return null;
        final x = asked;
        asked = null;
        return x;
      });
      addTearDown(() =>
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const BimApp());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(sheet), findsOneWidget);
      // De retour dans l'appli autrement que par le widget : rien ne s'ouvre en plus.
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(sheet), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      debugDefaultTargetPlatformOverride = null; // à rendre avant la fin d'un essai d'écran
    });
  }

  test('un nom sans son émoji', () {
    expect(
        [for (final x in ['📱 Face cam libre', '✂️ Montage + Publer', '🗂️ Tri', '« Les types »', '3 vidéos', 'À voir', '🔥']) sansEmoji(x)],
        ['Face cam libre', 'Montage + Publer', 'Tri', '« Les types »', '3 vidéos', 'À voir', '🔥']);
  });

  test('le widget suit le filtre de Today', () async {
    final today = ymd(DateTime.now());
    store.tasks.addAll([
      Task(title: 'Montage', domain: 'Contenu', priority: 1, source: 'essai', meta: daily()),
      task('Virement', pickedOn: today),
    ]);
    Future<Map> read() async {
      await store.feedWidget();
      return jsonDecode((await SharedPreferences.getInstance()).getString('widget')!) as Map;
    }

    Future<List> names() async => [for (final t in (await read())['tasks']) t['t']];
    expect(await names(), ['Virement']);
    expect((await read())['hid'], isTrue);
    store.setTodayFilter({0, 1}, {0, 1});
    expect(await names(), ['Virement', 'Montage']);
    expect((await read())['hid'], isNull);
    store.setTodayFilter({0, 1}, {1});
    expect(await names(), ['Montage']);
    store.setTodayFilter({0}, {0, 1});
  });

  test('le widget : le nom court de ce qui revient, le nom entier du reste', () async {
    final today = ymd(DateTime.now());
    store.tasks.addAll([
      task('📜 Maxime · Short', meta: daily({'type': 'maxime', 'compte': 'maximes', 'themes': {today: ['Amour-propre']}})),
      task('🎭 Deux mots · Short', meta: daily({'compte': 'impros', 'nombres': {today: 1}})),
      task('🎬 Vlog · Rue', meta: daily()),
      task('🎯 Vlog · Défi', meta: daily()),
      task('Stage · Vérifier la salle', pickedOn: today),
    ]);
    await store.feedWidget();
    final prefs = await SharedPreferences.getInstance();
    final l = jsonDecode(prefs.getString('widget')!)['tasks'] as List;
    // Pas de sujet, pas d'émoji, pas de « 0 » ; deux noms qui se confondraient restent entiers.
    expect({for (final t in l) t['t']: t['n']},
        {'Maxime': null, 'Deux mots': '1', 'Vlog · Rue': null, 'Vlog · Défi': null, 'Stage · Vérifier la salle': null});
  });
}
