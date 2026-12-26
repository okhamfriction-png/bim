import 'dart:convert';
import 'dart:io';

import 'package:bim/models.dart';
import 'package:bim/rangs.dart';
import 'package:bim/sante.dart';
import 'package:bim/series.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Les séries et les rangs : les mêmes cas que le bureau (mcp/essais/series.json).
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    store.tasks.clear();
    store.schedule.events.clear();
  });

  final j = jsonDecode(File('mcp/essais/series.json').readAsStringSync()) as Map;
  Set<String> jours(List? l) => {
        for (final x in l ?? const [])
          if ('$x'.contains('..'))
            for (var d = dateOf('$x'.split('..')[0]), fin = dateOf('$x'.split('..')[1]);
                !d.isAfter(fin);
                d = DateTime(d.year, d.month, d.day + 1))
              ymd(d)
          else
            '$x'
      };
  for (final c in j['cas'] as List) {
    test(c['nom'], () {
      final auj = dateOf(c['auj'] ?? j['auj']), depuis = dateOf(c['depuis'] ?? '2025-01-01');
      final faits = jours(c['faits']), rates = jours(c['rates']);
      bool attendu(DateTime d) => (c['jours'] as List? ?? const [1, 2, 3, 4, 5, 6, 7]).contains(d.weekday);
      bool? tenu(DateTime d) => faits.contains(ymd(d)) ? true : (rates.contains(ymd(d)) ? false : null);
      final s = serieDe(auj, depuis, attendu: attendu, tenu: tenu);
      final r = recordDe(auj, depuis, s.jours, attendu: attendu, tenu: tenu);
      final i = rangIndex(s.jours);
      expect([s.jours, s.attend, r], c['attendu']);
      expect(i < 0 ? null : rangs[i].nom, c['rang']);
    });
  }

  DateTime ilYa(int n) {
    final d = DateTime.now();
    return DateTime(d.year, d.month, d.day - n);
  }

  /// `n` jours de santé tenus d'affilée, jusqu'à il y a `fin` jours.
  void sante(String k, int n, {int fin = 1}) {
    for (var i = fin; i < fin + n; i++) {
      store.cycleHealth(ymd(ilYa(i)), k);
    }
  }

  test('la santé et les tâches de la semaine, la plus longue d\'abord ; le reste ne compte pas', () {
    sante('m', 8);
    sante('p', 3);
    Task t(String id, Map<String, dynamic> meta) => Task.fromJson({
          'id': id, 'title': id, 'domain': 'Contenu', 'status': 'todo', 'priority': 0, 'rank': 1,
          'createdAt': ilYa(60).millisecondsSinceEpoch, 'updatedAt': 1, 'subs': [], 'meta': meta,
        });
    store.tasks.addAll([
      t('chaque-jour', {
        'type': 'video', 'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'depuis': ymd(ilYa(40)),
        'faits': [for (var i = 1; i <= 15; i++) ymd(ilYa(i))],
      }),
      t('chaque-mois', {'repete': 'mois', 'faits': [ymd(ilYa(1))]}),
      t('une-fois', {'faits': [ymd(ilYa(1))]}),
    ]);
    final l = objectifs();
    expect([for (final o in l.take(3)) (o.id, o.jours, o.rang?.nom)],
        [('chaque-jour', 15, 'Argent'), ('sante-m', 8, 'Bronze'), ('sante-p', 3, null)]);
    expect(l.length, 6); // cinq cases, une tâche
  });

  Future<void> show(WidgetTester tester, Widget child, {double w = 1080}) async {
    tester.view.physicalSize = Size(w, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
  }

  void ecran(String nom, Future<void> Function(WidgetTester) f) => testWidgets(nom, (t) async {
        await f(t);
        await t.pump(const Duration(seconds: 3)); // la synchro en attente
        debugDefaultTargetPlatformOverride = null;
      });

  ecran('rien avant sept jours, puis une médaille ; éteinte si la veille manque', (tester) async {
    sante('m', 6);
    await show(tester, const RangsBande());
    expect(find.byType(Medaille), findsNothing);
    store.cycleHealth(ymd(ilYa(7)), 'm');
    await tester.pump();
    expect(find.text('7 jours'), findsOneWidget);
    expect(find.text('Bronze'), findsOneWidget);
    sante('l', 16, fin: 2);
    await tester.pump();
    expect(find.text('2 semaines'), findsOneWidget);
    expect(find.text('Hier à cocher'), findsOneWidget);
    store.cycleHealth(ymd(ilYa(1)), 'l');
    await tester.pump();
    expect(find.text('Argent · 17 j'), findsOneWidget);
  });

  ecran('cinq médailles sur un petit écran, la fiche et la santé tiennent', (tester) async {
    for (final (i, k) in ['p', 'm', 'r', 'l', 't'].indexed) {
      sante(k, [400, 95, 31, 22, 7][i]);
    }
    await show(tester, const Column(children: [RangsBande(), SanteSept(), SeriesSheet()]), w: 960);
    expect(find.byType(Medaille), findsNWidgets(5));
    for (final r in ['1 an', '3 mois', '1 mois', '3 semaines', '7 jours']) {
      expect(find.text(r), findsNWidgets(2)); // la médaille, puis l'échelle
    }
    expect(find.text('400 j'), findsNWidgets(2)); // sous l'icône, puis dans la fiche
    expect(tester.takeException(), isNull);
  });

  ecran('la fête : une fois par rang, pas à l\'ouverture ni quand on recoche', (tester) async {
    sante('m', 6);
    await show(tester, const SizedBox(height: 700, child: RangFete()));
    Future<bool> fete() async {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 600));
      final v = find.text('Rang Bronze').evaluate().isNotEmpty;
      await tester.pumpAndSettle();
      return v;
    }

    expect(await fete(), isFalse);
    final auj = ymd(ilYa(0));
    store.cycleHealth(auj, 'm');
    expect(await fete(), isTrue);
    store.cycleHealth(auj, 'm'); // deux paniers
    store.cycleHealth(auj, 'm'); // effacée
    store.cycleHealth(auj, 'm'); // recochée
    expect(await fete(), isFalse);
  });
}
