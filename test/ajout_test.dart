// Le « + » de chaque bloc ajoute là où il est, et le widget ne montre que l'essentiel.
import 'dart:convert';
import 'dart:io';

import 'package:bim/ajout.dart';
import 'package:bim/echanger.dart';
import 'package:bim/avenir.dart';
import 'package:bim/heures.dart';
import 'package:bim/huit.dart';
import 'package:bim/main.dart';
import 'package:bim/models.dart';
import 'package:bim/rappels.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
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
      expect(find.byType(AddPlus), findsNWidgets(3));
      final x = {for (var i = 0; i < 3; i++) tester.getCenter(find.byType(AddPlus).at(i)).dx};
      expect(x.length, 1);
      // Le titre d'un bloc se lit en entier, même avec ses boutons.
      for (final t in ['Today', 'À venir', 'To do']) {
        final r = tester.renderObject<RenderBox>(find.text(t).first);
        expect(r.size.width, greaterThanOrEqualTo(r.getMaxIntrinsicWidth(double.infinity)), reason: t);
      }
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('le « + » de Today mène aussi à un rappel', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plutôt un rappel'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderSheet), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('le « + » de Today ajoute une tâche du jour, sans demander où', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter à Today'), findsOneWidget);
    expect(find.byType(Segmented), findsNothing);
    expect(find.byType(PrioPicks), findsNothing);
    await tester.enterText(find.byType(TextField), 'virement théâtre');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    final t = store.tasks.single;
    expect((t.title, t.pickedOn, t.priority), ('Virement théâtre', ymd(DateTime.now()), 0));
    // Elle a son heure : la prochaine de libre, puisqu'il n'en a pas choisi d'autre.
    expect(t.heureLe(DateTime.now()), heureLibre(const [], DateTime.now()));
    expect(Store.stays(t), isFalse);
    // Le bloc ne s'est pas refermé sous le doigt.
    expect(store.openSections.contains('plie-today'), isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  Task faceCam() => Task(title: 'Face cam', domain: 'Contenu', source: 'essai', meta: {
        'type': 'video', 'formatIdees': 'face', 'compte': 'vidéos',
        'idees': [for (final x in ['Le regard', 'La peur', 'Le silence']) {'texte': x, 'etat': 'reserve'}],
      });

  for (final width in [360.0, 640.0]) {
    testWidgets('le « + » de Today montre la face cam et ses idées ; on en coche deux, à $width px', (tester) async {
      store.tasks.addAll([faceCam(), Task(title: 'Compta', domain: 'Personnel', source: 'essai')]);
      await open(tester, width: width);
      await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
      await tester.pumpAndSettle();
      final ligne = find.widgetWithText(LigneExistante, 'Face cam');
      expect(find.descendant(of: ligne, matching: find.text('3')), findsOneWidget); // combien d'idées
      expect(find.widgetWithText(LigneExistante, 'Compta'), findsOneWidget);
      expect(find.text('Ajouter'), findsNothing); // rien n'est écrit : pas de bouton qui ne ferait rien
      await tester.tap(ligne);
      await tester.pumpAndSettle();
      for (final x in ['Le regard', 'Le silence']) {
        await tester.tap(find.text(x));
        await tester.pump();
      }
      await tester.tap(find.textContaining('Mettre à'));
      await tester.pumpAndSettle();
      final t = store.tasks.first, n = DateTime.now();
      expect([t.pickedOn, ...t.themesPoses(n)], [ymd(n), 'Le regard', 'Le silence']);
      expect(find.text('Le regard · Le silence'), findsOneWidget); // ce qu'il a prévu se lit dans Today
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect([t.pickedOn, ...t.themesPoses(n)], [null]);
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('écrire cherche dans ce qui existe, ou crée une tâche nouvelle', (tester) async {
    store.tasks.addAll([faceCam(), Task(title: 'Compta', domain: 'Personnel', source: 'essai')]);
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'càm');
    await tester.pumpAndSettle();
    expect(find.byType(LigneExistante), findsOneWidget);
    expect(find.widgetWithText(LigneExistante, 'Face cam'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'virement théâtre');
    await tester.pumpAndSettle();
    expect(find.byType(LigneExistante), findsNothing);
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(store.tasks.last.title, 'Virement théâtre');
    expect(store.tasks.last.pickedOn, ymd(DateTime.now()));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('l\'heure libre touchée dans la journée est celle de la tâche reprise', (tester) async {
    store.tasks.addAll([faceCam(), Task(title: 'Compta', domain: 'Personnel', source: 'essai')]);
    for (final nom in ['Face cam', 'Compta']) {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: Builder(
          builder: (c) => TextButton(onPressed: () => sheet<void>(c, const AddTaskSheet(into: 'today', heure: 22 * 60)), child: const Text('ouvrir'))))));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(LigneExistante, nom));
      await tester.pumpAndSettle();
      expect(find.text('Mettre à 22 h'), findsOneWidget); // ce qui s'y trouve passera après
      await tester.tap(find.textContaining('Mettre à'));
      await tester.pumpAndSettle();
    }
    expect([for (final t in store.tasks) t.pickedOn], [ymd(DateTime.now()), ymd(DateTime.now())]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('son heure tient sur une ligne ; un appui montre toutes les heures, un autre la choisit', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle tâche du jour'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'virement théâtre');
    final grille = find.byType(HeureGrille);
    Finder heure(String h) => find.descendant(of: grille, matching: find.text(h));
    final h = hm(heureLibre(const [], DateTime.now()));
    expect(heure('À $h'), findsOneWidget);
    expect(heure('23 h 30'), findsNothing);
    await tester.tap(heure('À $h'));
    await tester.pumpAndSettle();
    await tester.tap(heure('23 h 30'));
    await tester.pumpAndSettle();
    expect(heure('À 23 h 30'), findsOneWidget);
    expect(heure('6 h'), findsNothing);
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(store.tasks.single.heureLe(DateTime.now()), 23 * 60 + 30);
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

  Future<Map> widget() async {
    await store.feedWidget();
    return jsonDecode((await SharedPreferences.getInstance()).getString('widget')!) as Map;
  }

  test('le widget montre la journée dans l\'ordre des heures, puis le To do', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS; // pas de notifications à poser ici
    final now = DateTime.now(), today = ymd(now);
    store.tasks.addAll([
      Task(title: 'Montage', domain: 'Contenu', priority: 1, meta: daily({'heure': 840, 'duree': 90})),
      task('Virement', pickedOn: today, meta: {'heures': {today: 570}}),
      task('Un jour'),
    ]);
    store.schedule.events.add({'id': 'x', 'date': today, 'start': 720, 'label': '🏋️ Musculation · jambes'});
    var w = await widget();
    List<(Object?, Object?)> lignes() => [for (final l in w['days'][today]['lines']) (l['h'], l['l'])];
    expect(lignes(), [('9h30', 'Virement'), ('12 h', 'Musculation'), ('14 h', 'Montage')]);
    // Le travail prévu, sans le sport ni l'administratif personnel ; faite, elle compte encore.
    expect((w['days'][today]['work'], w['days'][today]['fin']), (150, 930));
    expect([for (final t in w['tasks']) t['t']], ['Un jour']);
    store.toggleDone(store.tasks.first);
    w = await widget();
    expect(lignes().length, 2);
    expect(w['days'][today]['work'], 150);
    // Demain est déjà là : ce qui revient, à son heure.
    final demain = ymd(DateTime(now.year, now.month, now.day + 1));
    expect([for (final l in w['days'][demain]['lines']) (l['h'], l['l'])], [('14 h', 'Montage')]);
    debugDefaultTargetPlatformOverride = null;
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
    final l = (await widget())['days'][today]['lines'] as List;
    // Pas de sujet, pas d'émoji, pas de « 0 » ; deux noms qui se confondraient restent entiers.
    expect({for (final t in l) t['l']: t['n']},
        {'Maxime': null, 'Deux mots': '1', 'Vlog · Rue': null, 'Vlog · Défi': null, 'Stage · Vérifier la salle': null});
  });
}
