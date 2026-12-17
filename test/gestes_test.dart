import 'dart:convert';
import 'dart:io';

import 'package:bim/evenement.dart';
import 'package:bim/gestes.dart';
import 'package:bim/google.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Changer ses agendas Google depuis Bim.
void main() {
  List<String> tidy(List items) => [for (final x in items) jsonEncode({for (final k in (x as Map).keys.toList()..sort()) k: x[k]})]..sort();
  final today = ymd(DateTime.now());
  Map<String, dynamic> event(Map<String, dynamic> more) =>
      {'a': 'x', 'u': '1', 'd': today, 's': 600, 'e': 660, 't': 'Point', ...more};

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
    await agendas.load();
  });
  setUp(() {
    store.repo = store.token = '';
    agendas
      ..raw = [{'id': 'x', 'nom': 'Perso', 'url': 'u', 'updatedAt': 1}, {'id': 'y', 'nom': 'Fériés', 'url': 'v', 'updatedAt': 1}]
      ..events = []
      ..states = {'x': {'ok': true, 'ecrit': true}, 'y': {'ok': true}}
      ..answers = {}
      ..pending = [];
  });

  test('les mêmes règles que le Mac et le bureau', () {
    final cases = jsonDecode(File('mcp/essais/gestes.json').readAsStringSync()) as List;
    for (final c in cases) {
      final items = [for (final x in c['items']) Map<String, dynamic>.from(x)];
      expect(tidy(applyGesture(items, c['geste'])), tidy(c['attendu']), reason: c['nom']);
    }
  });

  test('un événement relu pour le modifier garde son début et sa fin', () {
    expect(whole(event({})), {'t': 'Point', 'l': '', 'd': today, 's': 600, 'f': today, 'e': 660});
    final party = {'t': 'Soirée', 'd': '2026-12-18', 's': 1200, 'f': '2026-12-19', 'e': 0, 'l': ''};
    expect(whole(pieces(party, {}).single), party);
    final days = {'t': 'Congés', 'j': true, 'd': '2026-12-18', 's': 0, 'f': '2026-12-20', 'e': 0, 'l': ''};
    for (final x in pieces(days, {})) {
      expect(whole(x), days);
    }
  });

  test('le geste part, Bim le montre déjà, et la réponse du Mac le clôt', () async {
    final files = <String, dynamic>{
      'agendas.json': {'v': 1, 'items': [for (final a in agendas.raw) Map.of(a)]},
      'google.json': {'v': 1, 'agendas': agendas.states, 'items': [event({})], 'gestes': {}},
      'gestes.json': {'v': 1, 'items': [{'id': 'fait', 'at': 1, 'op': 'suppr'}]},
    };
    final client = MockClient((r) async {
      final name = r.url.pathSegments.last;
      if (r.method == 'PUT') {
        files[name] = jsonDecode(utf8.decode(base64.decode(jsonDecode(r.body)['content'])));
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode({'sha': 's', 'content': base64.encode(utf8.encode(jsonEncode(files[name])))}), 200);
    });
    await http.runWithClient(() async {
      store..repo = 'a/b'..token = 't';
      await agendas.sync();
      expect(agendas.on(DateTime.now()).single['t'], 'Point');
      agendas.edit(agendas.events.single, {'t': 'Point client', 'l': '', 'd': today, 's': 620, 'f': today, 'e': 680});
      expect(agendas.on(DateTime.now()).single['t'], 'Point client');
      expect(agendas.waits(agendas.events.single), isTrue);
      await agendas.sync();
      final sent = files['gestes.json']['items'] as List;
      expect([for (final g in sent) g['op']], ['modif'], reason: 'les vieux gestes sont balayés');
      expect((sent.single['u'], sent.single['d']), ('1', today));
      // Le Mac l'a fait.
      files['google.json'] = {
        ...files['google.json'] as Map,
        'items': [event({'t': 'Point client', 's': 620, 'e': 680})],
        'gestes': {sent.single['id']: {'ok': true}},
      };
      await agendas.sync();
      expect(agendas.pending, isEmpty);
      expect(agendas.on(DateTime.now()).single['s'], 620);
      expect(agendas.refusals, isEmpty);
    }, () => client);
    store.repo = store.token = '';
  });

  testWidgets('ajouter un événement, dans le seul agenda qui s\'écrit', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: EventSheet()))));
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    expect(agendas.pending, isEmpty, reason: 'sans nom, rien ne part');
    expect(find.text('Écris d\'abord son nom ici'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'dentiste');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    final g = agendas.pending.single;
    expect((g['op'], g['a'], g['ev']['t'], g['ev']['j']), ('ajout', 'x', 'Dentiste', true));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('supprimer demande, et dans une série demande lesquels', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    agendas.events = [
      event({'o': '${today}T09:00:00+00:00'}),
      {...event({'o': '2099-01-01T09:00:00+00:00'}), 'd': '2099-01-01'},
    ];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => openGoogle(c, agendas.on(DateTime.now()).single),
                    child: const Text('ouvrir'))))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    expect(agendas.pending, isEmpty);
    await tester.tap(find.text('Celui-ci et les suivants'));
    await tester.pumpAndSettle();
    expect((agendas.pending.single['op'], agendas.pending.single['q']), ('suppr', 'suite'));
    expect(agendas.events, isEmpty);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('un agenda en lecture seule ne propose rien', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => openGoogle(c, event({'a': 'y'})), child: const Text('ouvrir'))))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier'), findsNothing);
    expect(find.byTooltip('Supprimer'), findsNothing);
  });

  testWidgets('un refus de Google se lit, puis se ferme', (tester) async {
    agendas.answers = {'g': {'ok': false, 'erreur': 'Introuvable', 'op': 'modif', 't': 'Point', 'le': nowMs()}};
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: agendas,
                builder: (c, _) => Column(children: [for (final (id, r) in agendas.refusals) RefusalLine(id, r)])))));
    expect(find.text('« Point » n\'a pas été modifié dans Google. Introuvable.'), findsOneWidget);
    await tester.tap(find.byTooltip('J\'ai lu'));
    await tester.pump();
    expect(find.byType(RefusalLine), findsNothing);
  });
}
