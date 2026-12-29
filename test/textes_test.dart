// Les textes d'une tâche : copier et modifier d'une icône, une carte à la fois.
import 'dart:io';

import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:bim/types.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Les vraies lettres : la police d'essai est trop large pour juger de ce qui tient sur une ligne.
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(File('$dir/Roboto-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
  });

  Task maxime([Map<String, dynamic> more = const {}]) {
    final t = Task(title: 'Maxime', domain: 'Contenu', priority: 0, source: 'essai', meta: {
      'type': 'maxime', 'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'depuis': '2026-01-01', ...more,
    });
    store.tasks.add(t);
    return t;
  }

  Future<void> show(WidgetTester tester, Task t, {double width = 411}) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(child: TaskLine(t, showPrio: true, onDone: () {})))));
    await tester.tap(find.text(t.title));
    await tester.pumpAndSettle();
  }

  Finder pencil(int i) => find.byTooltip('Modifier').at(i);

  testWidgets('le crayon du script n\'ouvre que ses temps, et le reste ne bouge pas', (tester) async {
    final t = maxime({
      'script': 'QUESTION\nTu as peur ?\n\nMAXIME\nOse.\n\nCONCLUSION\nVoilà.',
      'description': 'Ma légende',
    });
    await show(tester, t);
    expect(find.text('Copier'), findsNothing); // l'icône suffit
    expect(find.byTooltip('Copier'), findsNWidgets(2));
    await tester.tap(pencil(0));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    await tester.enterText(find.byType(TextField).at(1), 'Ose, maintenant.');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final x = Texts.ofTask(t);
    expect(x.script.map((s) => s.$3), ['Tu as peur ?', 'Ose, maintenant.', 'Voilà.']);
    expect(x.description, 'Ma légende');
    expect(find.text('Ose, maintenant.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('le crayon de la description n\'a qu\'un champ, et garde le script d\'un bloc', (tester) async {
    final raw = 'QUESTION\nTu as peur ?\n\nMAXIME\nOse.';
    final t = maxime({'script': raw, 'description': 'Ma légende'});
    await show(tester, t);
    await tester.tap(pencil(1));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ma nouvelle légende');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect((t.meta['script'], t.meta['description']), (raw, 'Ma nouvelle légende'));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('annuler ne change rien', (tester) async {
    final t = maxime({'description': 'Ma légende'});
    await show(tester, t);
    await tester.tap(pencil(0));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Autre chose');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(t.meta['description'], 'Ma légende');
  });

  testWidgets('une vidéo parmi trois : son hook, ses notes et ce qu\'on y a ajouté, à 340 px', (tester) async {
    final t = Task(title: 'Vidéos', domain: 'Contenu', priority: 0, source: 'essai', meta: {'type': 'video'}, subs: [
      Sub('Vidéo 1', note: 'Penser au micro', parts: {'hook': 'Vingt ans de métier', 'miniature': 'Fond noir'}),
      Sub('Vidéo 2'),
    ]);
    store.tasks.add(t);
    await show(tester, t, width: 340);
    await tester.tap(find.text('Vidéo 1'));
    await tester.pumpAndSettle();
    for (final (i, text) in ['Vingt-deux ans de métier', 'Fond blanc', 'Penser aux piles'].indexed) {
      await tester.tap(pencil(i));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
    }
    final s = t.subs.first;
    expect((s.parts['hook'], s.parts['miniature'], s.note),
        ('Vingt-deux ans de métier', 'Fond blanc', 'Penser aux piles'));
    expect(s.parts.containsKey('Notes'), isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('« Modifier les textes » ne reste que s\'il manque un texte', (tester) async {
    final t = maxime({'maxime': 'Ose.', 'description': 'Ma légende'});
    await show(tester, t);
    expect(find.text('Modifier les textes'), findsOneWidget); // le hook, à ajouter
    store.setTexts(t, null, {'hook': 'Un hook'}, script: false);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
    await show(tester, t);
    expect(find.text('Modifier les textes'), findsNothing);
    expect(find.byTooltip('Modifier'), findsNWidgets(3));
  });

  testWidgets('l\'historique se copie, il ne se récrit pas', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: TextCards(Texts('Un hook', '', [], []), Colors.orange))));
    expect(find.byTooltip('Copier'), findsOneWidget);
    expect(find.byTooltip('Modifier'), findsNothing);
  });
}
