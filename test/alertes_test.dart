// Prévenir à l'heure de chaque chose à faire : ce qui s'annonce, quand, jusqu'à quand ; et ce que l'écran demande
// quand le téléphone bloque Bim.
import 'dart:convert';

import 'package:bim/alertes.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'heures_test.dart' show compose, date, jour, revient;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// « 11:30 → 12:30 Story + prospects » : de quoi lire une journée d'alertes d'un coup.
  List<String> lire(List<Map<String, dynamic>> l) {
    String h(int ms) {
      if (ms == 0) return 'coche';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${d.day == jour.day ? d.hour : 24}:${'${d.minute}'.padLeft(2, '0')}';
    }

    return [for (final x in l) '${h(x['h'] as int)} → ${h(x['f'] as int)} ${x['t']}'];
  }

  List<Map<String, dynamic>> annonces(List<Task> taches,
          {List<Map<String, dynamic>> dates = const [],
          List<Map<String, dynamic>> google = const [],
          List<Task> faites = const []}) =>
      alertesDuJour(compose(taches, dates: dates, google: google, faites: faites), jour, [...taches, ...faites]);

  group('ce qui s\'annonce', () {
    test('chaque chose à faire, à l\'heure pile, sous son nom sans émoji, jusqu\'à ce que la suite commence', () {
      final l = annonces([
        revient('📲 Story + prospects', meta: {'heure': 690, 'duree': 30}),
        revient('📜 Maxime · Short', meta: {'heure': 840, 'duree': 120}),
      ], dates: [
        date(1230, '📊 Bilan'),
      ]);
      expect(lire(l), ['11:30 → 14:00 Story + prospects', '14:00 → 20:30 Maxime · Short', '20:30 → 24:00 Bilan']);
      expect(l.first['i'], 'story');
      expect({for (final x in l) x['k']}.length, 3);
    });

    test('ni ce qui est fait, ni ce qui attend son heure, ni une journée entière', () {
      expect(
          lire(annonces([
            revient('Trame YouTube'),
            revient('Relance pro', meta: {'heure': 540}),
          ], faites: [
            revient('📲 Story + prospects', meta: {'heure': 690}),
          ], google: [
            {'a': 'x', 'u': 'f', 's': 0, 'e': 1440, 't': 'Jour de l\'an', 'j': true},
            {'a': 'x', 'u': 'r', 's': 900, 'e': 960, 't': 'Entretien', 'j': false},
          ])),
          ['9:00 → 11:30 Relance pro', '15:00 → 24:00 Entretien']);
    });

    test('un rendez-vous au milieu d\'une tâche ne l\'efface pas avant sa fin', () {
      expect(
          lire(annonces([revient('Relance pro', meta: {'heure': 540, 'duree': 120})], google: [
            {'a': 'x', 'u': 'r', 's': 600, 'e': 630, 't': 'Entretien', 'j': false},
          ])),
          ['9:00 → 11:00 Relance pro', '10:00 → 24:00 Entretien']);
    });

    test('déplacée, c\'est une autre alerte : elle sonne à sa nouvelle heure', () {
      final t = revient('Relance pro', meta: {'heure': 540});
      final avant = annonces([t]).single['k'];
      t.meta['heures'] = {ymd(jour): 660};
      expect(annonces([t]).single['k'], isNot(avant));
      expect(lire(annonces([t])), ['11:00 → 24:00 Relance pro']);
    });
  });

  group('appli fermée', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.macOS);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('un rappel reste jusqu\'à sa coche, et la relecture n\'écrit rien dans les données', () async {
      final demain = DateTime.now().add(const Duration(days: 1));
      final doc = Doc([
        Task(title: 'Ranger', domain: 'Personnel', pickedOn: ymd(demain), meta: {'heures': {ymd(demain): 600}}),
      ], Schedule(events: [
        {'id': 'a', 'rappel': true, 'date': ymd(demain), 'start': 900, 'label': 'Appeler Noémie', 'done': false},
      ]))
          .encode();
      SharedPreferences.setMockInitialValues({'doc': doc});
      await Store().relire();
      final p = await SharedPreferences.getInstance();
      final l = (jsonDecode(p.getString('alertes')!) as List).cast<Map<String, dynamic>>();
      final r = l.singleWhere((x) => x['t'] == 'Appeler Noémie');
      expect(r['f'], 0);
      expect(l.map((x) => x['t']), contains('Ranger'));
      expect(r['h'], DateTime(demain.year, demain.month, demain.day, 15).millisecondsSinceEpoch);
      expect(p.getString('widget'), isNotNull);
      expect(p.getString('doc'), doc);
    });
  });

  test('appli fermée, ce qui a changé sur le Mac arrive aux alertes : on lit le dépôt, on n\'y écrit pas', () async {
    final demain = DateTime.now().add(const Duration(days: 1)), d = ymd(demain);
    Task t(int heure, int at) => Task(
        id: 'x', title: 'Ranger', domain: 'Personnel', updatedAt: at, pickedOn: d, meta: {'heures': {d: heure}});
    final ici = Doc([t(600, 1)], Schedule()).encode(), ailleurs = Doc([t(660, 2)], Schedule()).encode();
    SharedPreferences.setMockInitialValues({'doc': ici, 'repo': 'moi/essai', 'token': 'essai'});
    final gestes = <String>[];
    final client = MockClient((r) async {
      gestes.add('${r.method} ${r.url.pathSegments.last}');
      return r.url.path.endsWith('backlog.json')
          ? http.Response(jsonEncode({'sha': 's', 'content': base64.encode(utf8.encode(ailleurs))}), 200)
          : http.Response('', 404);
    });
    store
      ..repo = 'moi/essai'
      ..token = 'essai';
    addTearDown(() => store
      ..repo = ''
      ..token = '');
    await http.runWithClient(Store().relire, () => client);
    final p = await SharedPreferences.getInstance();
    final l = (jsonDecode(p.getString('alertes')!) as List).cast<Map<String, dynamic>>();
    expect([for (final x in l) if (x['t'] == 'Ranger') x['h']],
        [DateTime(demain.year, demain.month, demain.day, 11).millisecondsSinceEpoch]);
    expect(gestes, isNotEmpty);
    expect(gestes.where((g) => !g.startsWith('GET')), isEmpty);
    expect(p.getString('doc'), ici);
  });

  group('quand le téléphone bloque Bim', () {
    const canal = MethodChannel('bim/alertes');
    final dits = <String>[];
    var etat = <String, bool>{};
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      dits.clear();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
        dits.add(c.method);
        return c.method == 'etat' ? etat : null;
      });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, null);
      alertes
        ..connu = false
        ..notifs = true
        ..partout = true
        ..tu = false;
    });

    Future<void> montrer(WidgetTester tester, Widget w) async {
      tester.view.physicalSize = const Size(411, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w))));
      await alertes.lire();
      await tester.pumpAndSettle();
    }

    testWidgets('Today le dit, « Autoriser » ouvre le réglage, la croix retire la bande pour de bon', (tester) async {
      etat = {'notifs': true, 'partout': false};
      await montrer(tester, const AlertesBande());
      expect(find.textContaining('Ne pas déranger'), findsOneWidget);
      await tester.tap(find.text('Autoriser'));
      expect(dits, ['etat', 'autoriser']);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      expect(find.text('Autoriser'), findsNothing);
      await alertes.lire();
      await tester.pumpAndSettle();
      expect(find.text('Autoriser'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('tout est permis : rien à l\'écran ; la question d\'Android ne vient qu\'une fois', (tester) async {
      etat = {'notifs': false, 'partout': false};
      await montrer(tester, const AlertesBande());
      await alertes.lire();
      expect(dits, ['etat', 'demander', 'etat']);
      etat = {'notifs': true, 'partout': true};
      await alertes.lire();
      await tester.pumpAndSettle();
      expect(find.byType(TextButton), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('les réglages disent où on en est, et permettent d\'essayer', (tester) async {
      etat = {'notifs': true, 'partout': true};
      await montrer(tester, const SyncSheet());
      expect(find.text('NOTIFICATIONS'), findsOneWidget);
      await tester.ensureVisible(find.text('Essayer dans 10 secondes'));
      await tester.tap(find.text('Essayer dans 10 secondes'));
      await tester.pump();
      expect(dits.last, 'essayer');
      expect(find.textContaining('Verrouille ton téléphone'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('sur le web et le Mac, rien n\'en parle', (tester) async {
      // Personne au bout du fil : comme sur une page web.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, (_) => throw MissingPluginException());
      await montrer(tester, const SyncSheet());
      expect(find.text('NOTIFICATIONS'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
