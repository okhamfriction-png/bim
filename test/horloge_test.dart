// L'heure qu'il est, en haut de l'écran.
import 'package:bim/consignes.dart';
import 'package:bim/horloge.dart';
import 'package:bim/main.dart';
import 'package:bim/models.dart' show shortMonths;
import 'package:bim/store.dart';
import 'package:bim/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ajout_test.dart' show realFonts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(realFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    consignes.all = [];
  });

  test('toujours deux chiffres de minutes', () {
    expect([for (final (h, m) in [(0, 5), (9, 0), (14, 52)]) heureHorloge(DateTime(2027, 1, 1, h, m))], ['00:05', '09:00', '14:52']);
  });

  test('la date en toutes lettres, abrégée si la place manque', () {
    expect(dateHorloge(DateTime(2027, 1, 1)), ('Vendredi', '1er janvier'));
    expect(dateHorloge(DateTime(2027, 9, 22)), ('Mercredi', '22 septembre'));
    expect(dateHorloge(DateTime(2027, 9, 22), court: true), ('Mer.', '22 ${shortMonths[8]}'));
  });

  for (final width in [320.0, 340.0, 360.0, 411.0, 703.0]) {
    // Sur un tout petit écran, l'icône des consignes ne tenait déjà pas avec les autres.
    for (final avecConsignes in [false, true]) {
      testWidgets('elle se lit en haut, sans rien pousser ($width px${avecConsignes ? ', avec les consignes' : ''})', (tester) async {
        // Android, comme sur son téléphone : ses lettres et ses boutons, plus larges qu'au navigateur.
        if (avecConsignes) consignes.all = [{'id': '1', 'etat': 'faite', 'titre': 'Exemple'}];
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final avant = heureHorloge(DateTime.now());
        await tester.pumpWidget(const BimApp());
        await tester.pump(const Duration(seconds: 1));
        final dit = [
          for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(Horloge), matching: find.byType(Text))))
            t.data!
        ];
        expect([avant, heureHorloge(DateTime.now())], contains(dit.first));
        // La date à côté de l'heure, et plus dans Today.
        final courte = tester.widget<Horloge>(find.byType(Horloge)).court;
        final (jour, date) = dateHorloge(DateTime.now(), court: courte);
        expect(dit.skip(1), [jour, date]);
        if (width >= 411 && !avecConsignes) expect(courte, isFalse);
        final n = DateTime.now();
        expect(find.text('${cap(dayNames[n.weekday - 1].substring(0, 3))}. ${n.day}'), findsNothing);
        final h = tester.getRect(find.byType(Horloge));
        final logo = tester.getRect(find.byTooltip('Rafraîchir Bim'));
        final points = tester.getRect(find.byKey(const ValueKey('points-semaine')));
        final stats = tester.getRect(find.byIcon(Icons.insights_rounded));
        expect(h.top, lessThan(60));
        expect(h.center.dy, closeTo(logo.center.dy, 1));
        expect(h.left, greaterThan(logo.right));
        expect(h.right, lessThanOrEqualTo(tester.getRect(find.byTooltip('Récap des tâches à venir')).left));
        expect(points.center.dy, greaterThan(800));
        expect(points.center.dx, closeTo(stats.center.dx, 25));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      });
    }
  }
}
