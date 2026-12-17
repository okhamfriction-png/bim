import 'dart:convert';

import 'package:bim/google.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const url = 'https://calendar.google.com/calendar/ical/moi%40exemple.fr/private-abc123/basic.ics';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  setUp(() {
    agendas
      ..raw = []
      ..events = []
      ..states = {};
    store.schedule.events.clear();
  });

  test('on ajoute plusieurs comptes, et seulement une adresse de Google Agenda', () {
    expect(agendas.add('https://calendar.google.com/calendar/u/0/r'), isNotNull);
    expect(agendas.add('https://ailleurs.fr/calendar/ical/moi/private-abc/basic.ics'), isNotNull);
    expect(agendas.add('  $url '), isNull);
    expect(agendas.add(url), isNotNull, reason: 'déjà là');
    expect(agendas.add(url.replaceFirst('moi', 'pro')), isNull);
    expect([for (final a in agendas.all) a['nom']], ['moi@exemple.fr', 'pro@exemple.fr']);
    agendas.remove(agendas.all.first);
    expect([for (final a in agendas.all) a['nom']], ['pro@exemple.fr']);
    expect(agendas.raw.first['url'], '', reason: 'l\'adresse part avec lui');
    expect(agendas.add(url), isNull, reason: 'on peut le remettre');
  });

  test('les événements du jour, journée entière en tête, sans redite', () {
    agendas.add(url);
    final id = agendas.all.first['id'];
    final d = DateTime.now(), day = ymd(d);
    Map<String, dynamic> e(String t, int s, {String? a, bool j = false}) =>
        {'a': a ?? id, 'd': day, 's': s, 'e': s + 30, 't': t, if (j) 'j': true};
    agendas.events = [
      e('Point', 600),
      e('Entretien', 540),
      e('Férié', 0, j: true),
      e('Ancien compte', 700, a: 'parti'),
      {...e('Demain', 540), 'd': ymd(DateTime(d.year, d.month, d.day + 1))},
    ];
    store.schedule.events.add({'date': day, 'start': 600, 'label': 'point '});
    expect([for (final x in agendas.on(d)) x['t']], ['Férié', 'Entretien']);
  });

  test('la synchro : les adresses montent, celles d\'ailleurs arrivent, les événements se lisent', () async {
    final day = ymd(DateTime.now());
    final files = <String, String>{
      'agendas.json': jsonEncode({
        'v': 1,
        'items': [
          {'id': 'zzzz9999', 'nom': 'Téléphone', 'url': url.replaceFirst('moi', 'tel'), 'updatedAt': 5}
        ]
      }),
      'google.json': jsonEncode({
        'v': 1,
        'agendas': {
          'zzzz9999': {'ok': true, 'nom': 'x'}
        },
        'items': [
          {'a': 'zzzz9999', 'd': day, 's': 600, 'e': 660, 't': 'Réunion'}
        ]
      }),
    };
    var puts = 0;
    final hub = MockClient((r) async {
      final f = r.url.pathSegments.last;
      if (r.method == 'PUT') {
        puts++;
        final b = jsonDecode(r.body) as Map;
        expect(f, 'agendas.json', reason: 'l\'appli n\'écrit jamais les événements');
        files[f] = utf8.decode(base64.decode(b['content'] as String));
        return http.Response('{}', 200);
      }
      return files.containsKey(f)
          ? http.Response(
              jsonEncode({'sha': 's', 'content': base64.encode(utf8.encode(files[f]!))}), 200)
          : http.Response('{}', 404);
    });
    await store.load();
    store
      ..repo = 'essai/essai'
      ..token = 'essai';
    agendas.add(url);
    await http.runWithClient(agendas.sync, () => hub);
    expect(agendas.error, '');
    expect({for (final a in agendas.all) a['nom']}, {'moi@exemple.fr', 'Téléphone'});
    expect((jsonDecode(files['agendas.json']!)['items'] as List).length, 2);
    expect([for (final e in agendas.on(DateTime.now())) e['t']], ['Réunion']);
    await http.runWithClient(agendas.sync, () => hub);
    expect(puts, 1, reason: 'rien de neuf : rien d\'écrit');
    store
      ..repo = ''
      ..token = '';
  });
}
