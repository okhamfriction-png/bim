import 'dart:convert';
import 'dart:io';

import 'package:bim/notes.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La boîte de dépôt des Notes : posée en clair par `bim note` (mcp/essais/note_test.py), rangée chiffrée dans le
/// coffre quand il est ouvert. GitHub est un faux dépôt en mémoire.
void main() {
  final files = <String, String>{};
  final refused = <String>{};
  final client = MockClient((r) async {
    final name = r.url.pathSegments.last;
    if (r.method == 'PUT') {
      if (refused.contains(name)) return http.Response('{}', 500);
      files[name] = utf8.decode(base64.decode(jsonDecode(r.body)['content'] as String));
      return http.Response('{}', 200);
    }
    final f = files[name];
    return f == null
        ? http.Response('{}', 404)
        : http.Response(jsonEncode({'sha': 'x', 'content': base64.encode(utf8.encode(f))}), 200);
  });
  // Créer ou ouvrir le coffre lance déjà une synchro : attendre qu'elle finisse avant d'en demander une.
  Future<void> settle(Notes n) async {
    while (n.state == 'sync') {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }
  Future<void> sync(Notes n) async {
    await settle(n);
    await http.runWithClient(n.sync, () => client);
  }
  List waiting() => jsonDecode(files['depot.json']!)['notes'] as List;
  final depot = File('mcp/essais/depot.json').readAsStringSync();

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    store.repo = 'essai/bim-data';
    store.token = 'essai';
    files.clear();
    refused.clear();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('rangée dans le coffre, chiffrée, puis vidée ; rien tant qu\'il est fermé', () async {
    final n = Notes();
    await http.runWithClient(() async {
      await n.load();
      expect(await n.create('secret1'), isNull);
    }, () => client);
    await sync(n);
    files['depot.json'] = depot;
    n.lock();
    await sync(n);
    expect(waiting().length, 3);

    await http.runWithClient(() => n.unlock('secret1'), () => client);
    await settle(n); // ouvrir suffit
    expect([for (final x in n.all) (x.cat, x.title, x.body)], [
      ('Société', 'Adresse', '1 rue de l\'Exemple'),
      ('Mémos', 'Déjà supprimée', 'x'),
      ('Société', 'Numéro', '123 456'),
    ]);
    expect(waiting(), isEmpty);
    expect(files['notes.json'], isNot(contains('Exemple'))); // GitHub n'en voit que du texte illisible
    expect(jsonDecode(files['notes.json']!)['notes'], hasLength(3));

    // La même boîte repassée (un autre appareil l'avait gardée) : rien ne se double, rien ne revient.
    n.remove(n.all.firstWhere((x) => x.title == 'Déjà supprimée'));
    files['depot.json'] = depot;
    await sync(n);
    expect(n.all.length, 2);
    expect(waiting(), isEmpty);
  });

  test('coffre pas enregistré : la boîte garde tout', () async {
    final n = Notes();
    await http.runWithClient(() async {
      await n.load();
      await n.create('secret1');
    }, () => client);
    await sync(n);
    files['depot.json'] = depot;
    refused.add('notes.json');
    await sync(n);
    expect(n.state, 'error');
    expect(waiting().length, 3);
    refused.clear();
    await sync(n);
    expect(waiting(), isEmpty);
    expect(n.all.length, 3);
  });
}
