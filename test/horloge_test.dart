// L'heure qu'il est, en haut de l'écran.
import 'package:bim/consignes.dart';
import 'package:bim/horloge.dart';
import 'package:bim/main.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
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
    expect([for (final (h, m) in [(0, 5), (9, 0), (14, 52)]) heureHorloge(DateTime(2027, 1, 1, h, m))], ['0h05', '9h00', '14h52']);
  });

  for (final width in [340.0, 360.0, 411.0, 703.0]) {
    // Sur un tout petit écran, l'icône des consignes ne tenait déjà pas avec les autres.
    for (final avecConsignes in [false, if (width >= 411) true]) {
      testWidgets('elle se lit en haut, sans rien pousser ($width px${avecConsignes ? ', avec les consignes' : ''})', (tester) async {
        // Android, comme sur son téléphone : ses lettres et ses boutons, plus larges qu'au navigateur.
        if (avecConsignes) consignes.all = [{'id': '1', 'etat': 'faite', 'titre': 'Exemple'}];
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final avant = heureHorloge(DateTime.now());
        await tester.pumpWidget(const BimApp());
        await tester.pump(const Duration(seconds: 1));
        final dit = tester.widget<Text>(find.descendant(of: find.byType(Horloge), matching: find.byType(Text))).data;
        expect([avant, heureHorloge(DateTime.now())], contains(dit));
        // Le logo, l'heure en entier, les points au milieu, puis les icônes.
        final h = tester.getRect(find.byType(Horloge)), pts = tester.getRect(find.byType(WeekPoints));
        expect(h.top, lessThan(60));
        expect(h.height, 25);
        expect(h.left, greaterThan(tester.getRect(find.byTooltip('Rafraîchir Bim')).right));
        expect(pts.left, greaterThan(h.right));
        expect(pts.right, lessThanOrEqualTo(tester.getRect(find.byTooltip('Récap des tâches à venir')).left));
        // Ils se resserrent sur un petit écran, sans disparaître.
        expect(pts.height, greaterThanOrEqualTo(width >= 411 ? 29 : width >= 360 ? 24 : 14));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
      });
    }
  }
}
