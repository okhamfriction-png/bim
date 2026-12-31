import 'dart:convert';
import 'dart:io';

import 'package:bim/file_idees.dart';
import 'package:bim/models.dart';
import 'package:bim/recap.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:bim/ui.dart';
import 'package:bim/video.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les vidéos de Publier, telles que `bim video` les écrit (mcp/essais/video_test.py fait ce fichier).
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  late Task yt, short, rangee, idees;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final j = jsonDecode(File('mcp/essais/video.json').readAsStringSync());
    store.tasks
      ..clear()
      ..addAll([for (final t in j['tasks']) Task.fromJson(t)]);
    idees = store.tasks.firstWhere((t) => t.id == 'yt' || t.idees.isNotEmpty);
    Task v(String id) => store.tasks.firstWhere((t) => t.video['id'] == id);
    yt = v('S-0002');
    short = v('S-0003');
    rangee = v('S-0004');
  });

  int points([DateTime? from, DateTime? to]) => store
      .pointsBetween((from ?? DateTime(2020)).millisecondsSinceEpoch,
          (to ?? DateTime(2100)).millisecondsSinceEpoch)
      .values
      .fold(0, (a, b) => a + b);

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child))));
  }

  /// La plateforme d'essai se remet avant la fin d'un essai d'écran : Flutter le vérifie.
  void ecran(String nom, Future<void> Function(WidgetTester) f) => testWidgets(nom, (t) async {
        await f(t);
        debugDefaultTargetPlatformOverride = null;
      });

  test('un point par étape, le jour où elle a été validée', () {
    // YouTube : 21 et 22 ; short : 21 et 22 ; la rangée garde celui du 21.
    expect(points(), 5);
    expect(points(DateTime(2026, 12, 21), DateTime(2026, 12, 22)), 3);
    store.schedule.typePts['video'] = 3; // le barème des autres vidéos n'y change rien
    expect(points(), 5);
    store.schedule.typePts['video'] = 1;
  });

  test("l'historique a une ligne par étape, rangée comprise", () {
    final h = store.history(from: DateTime(2026, 12, 21), to: DateTime(2026, 12, 21));
    expect({for (final e in h) '${e.task.video['id']} ${e.step} ${e.points}'},
        {'S-0002 Écriture 1', 'S-0003 Écriture 1', 'S-0004 Écriture 1'});
  });

  test('la liste montre ce qui reste à faire : ni la finie, ni la rangée', () {
    expect(store.todayTasks(), contains(yt));
    expect(short.status, 'done');
    for (final t in [short, rangee]) {
      expect(store.todayTasks(), isNot(contains(t)));
    }
  });

  test('rien ne se coche ici', () {
    final avant = jsonEncode(yt.toJson()), fini = jsonEncode(short.toJson());
    store
      ..toggleSub(yt, yt.subs.last)
      ..toggleDone(yt)
      ..complete(yt)
      ..addSubs(yt, 'Étape en trop')
      ..toggleDone(short)
      ..reopen(short);
    expect((jsonEncode(yt.toJson()), jsonEncode(short.toJson())), (avant, fini));
  });

  test("deux copies : l'étape de Publier et le choix de Marouane restent tous les deux", () {
    final ici = Task.fromJson(jsonDecode(jsonEncode(yt.toJson())))
      ..priority = 0
      ..updatedAt = 20; // touchée ici après
    final labas = Task.fromJson(jsonDecode(jsonEncode(yt.toJson())))..updatedAt = 10;
    labas.subs[2].done = true;
    labas.meta['video'] = {...labas.video, 'maj': 10, 'etat': 'montage'};
    ici.keepVideo(labas);
    expect((ici.priority, ici.subsDone, ici.video['etat']), (0, 3, 'montage'));
    // Dans l'autre sens, la copie la plus récente de Publier ne recule pas.
    ici.keepVideo(yt);
    expect(ici.subsDone, 3);
  });

  test("l'idée devenue vidéo n'est ni proposée, ni dans les archives", () {
    expect([for (final i in idees.suggestions) i['texte']], ['Autre idée']);
    expect(idees.archivees, isEmpty);
  });

  test('un sujet, puis au plus une ligne', () {
    String l(String texte, [String? resume]) =>
        ligneIdee({'texte': texte, 'resume': ?resume});
    expect(l('Une question ?'), '');
    expect(l('Pilote — Raconter\nla suite.'), 'Raconter la suite.');
    expect(l('Mon titre\n\nAccroche.\nCorps.', 'Mon titre'), 'Accroche. Corps.');
    expect(l('Tout autre texte.', 'Résumé'), 'Tout autre texte.');
  });

  ecran('fermée : le titre et l\'étape en cours ; dépliée : la ligne et les étapes', (tester) async {
    await show(tester, TaskLine(yt, showPrio: true, onDone: () {}));
    expect(find.text(yt.title), findsOneWidget);
    expect(find.text('Plans Higgsfield'), findsOneWidget);
    expect(find.text('Écriture'), findsNothing);
    expect(find.byIcon(Icons.smart_display_rounded), findsOneWidget);
    await tester.tap(find.text(yt.title));
    await tester.pumpAndSettle();
    expect(find.text('Le pilote de la chaîne'), findsOneWidget);
    final y = [
      for (final s in ['Écriture', 'Tournage', 'Plans Higgsfield', 'Montage'])
        tester.getTopLeft(find.text(s)).dy
    ];
    expect(y, [...y]..sort());
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
    expect(find.text('Script'), findsNothing);
    // Toucher une étape ne coche rien : on dit où ça se passe.
    await tester.tap(find.text('Montage'));
    await tester.pump();
    expect(find.text('Ça se valide dans Publier.'), findsOneWidget);
    expect(yt.subsDone, 2);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  ecran('le texte d\'un short est là, replié', (tester) async {
    await show(tester, TaskLine(short, onDone: () {}));
    await tester.tap(find.text(short.title));
    await tester.pumpAndSettle();
    expect(find.text('Le texte du short'), findsNothing);
    await tester.tap(find.text('Script'));
    await tester.pumpAndSettle();
    expect(find.text('Le texte du short'), findsOneWidget);
  });

  ecran('priorité, jour, retrait : le peu qui se choisit ici', (tester) async {
    await show(tester, VideoLine(yt));
    await tester.tap(find.text(yt.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Priorité, jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('P0'));
    await tester.tap(find.byTooltip('Mettre dans Today'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mettre à'));
    await tester.pumpAndSettle();
    expect((yt.prio, yt.pickedToday), (0, true));
    await tester.tap(find.byTooltip('Retirer de Bim'));
    await tester.pumpAndSettle();
    expect(yt.deleted, isTrue);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(yt.deleted, isFalse);
  });

  ecran('depuis le récap, une vidéo ouvre ses réglages, pas la fiche à remplir', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: RecapSheet())));
    await tester.tap(find.textContaining('Persistantes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(yt.title));
    await tester.pumpAndSettle();
    expect(find.byType(VideoSheet), findsOneWidget);
  });

  ecran('la connexion : un signe vert, ou une croix rouge, sans mot', (tester) async {
    addTearDown(() => store
      ..repo = ''
      ..token = ''
      ..syncState = 'off');
    await show(tester, const SyncSign());
    expect(find.byIcon(Icons.close_rounded), findsOneWidget); // pas relié
    store
      ..repo = 'essai/essai'
      ..token = 'faux'
      ..syncState = 'ok';
    await show(tester, const SyncSign(size: 23));
    expect(tester.widget<Icon>(find.byIcon(Icons.wifi_rounded)).color, const Color(0xFF22C55E));
    store.syncState = 'error';
    await show(tester, const SyncSign(size: 24));
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });
}
