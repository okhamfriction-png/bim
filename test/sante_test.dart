import 'dart:convert';

import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Les essais se croient sur Android : pas de notifications à poser ici.
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() => store.schedule.events.clear());

  test('un appui, un panier ; un deuxième, deux ; un troisième efface', () {
    const d = '2026-12-14';
    expect(store.healthLevel(d, 'p'), 0);
    store.cycleHealth(d, 'p');
    expect((store.healthLevel(d, 'p'), store.health(d, 'p')), (1, true));
    store.cycleHealth(d, 'p');
    expect((store.healthLevel(d, 'p'), store.health(d, 'p')), (2, true));
    store.cycleHealth(d, 'p');
    expect((store.healthLevel(d, 'p'), store.health(d, 'p')), (0, null));
    expect(store.schedule.events.single.containsKey('p2'), isFalse);
  });

  test('la semaine compte les paniers', () {
    for (final (d, n) in [('2026-12-14', 2), ('2026-12-15', 1), ('2026-12-20', 2)]) {
      for (var i = 0; i < n; i++) {
        store.cycleHealth(d, 'm');
      }
    }
    store.cycleHealth('2026-12-21', 'm'); // la semaine d'après
    expect(store.healthIn('2026-12-14')['m'], 5);
    expect(store.healthTotal('2026-12-14'), 5);
  });

  test('ce qu\'une version plus ancienne a écrit se lit toujours', () {
    store.schedule.events.addAll([
      {'sante': '2026-12-14', 'p': true, 'm': false},
      // Décochée par une ancienne version restée au premier niveau : le second ne compte plus.
      {'sante': '2026-12-15', 'p': null, 'p2': true},
    ]);
    expect([store.healthLevel('2026-12-14', 'p'), store.healthLevel('2026-12-14', 'm')], [1, 0]);
    expect(store.healthLevel('2026-12-15', 'p'), 0);
    store.cycleHealth('2026-12-15', 'p');
    expect(store.healthLevel('2026-12-15', 'p'), 1);
  });

  test('le widget reçoit la santé d\'hier et d\'aujourd\'hui, case par case', () async {
    final now = DateTime.now();
    final eve = ymd(DateTime(now.year, now.month, now.day - 1));
    store.cycleHealth(eve, 'p');
    store.cycleHealth(eve, 'p');
    store.cycleHealth(eve, 'l');
    store.cycleHealth(ymd(now), 'r');
    await store.feedWidget();
    final prefs = await SharedPreferences.getInstance();
    final sante = jsonDecode(prefs.getString('widget')!)['sante'] as Map;
    expect(sante[eve], {'p': 2, 'm': 0, 'r': 0, 'l': 1, 't': 0});
    expect(sante[ymd(now)], {'p': 0, 'm': 0, 'r': 1, 'l': 0, 't': 0});
  });
}
