import 'package:bim/idees.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  Task example() {
    final t = Task(
      title: 'Story',
      note: 'Consigne\n💡 A',
      meta: {
        'repete': 'jours',
        'jours': [1, 2, 3, 4, 5, 6, 7],
        'formatIdees': 'story',
      },
    );
    for (final text in ['A', 'B', 'C', 'D']) {
      t.ajouterIdee(text);
    }
    t.meta['idees'][0]['etat'] = 'prevue';
    return t;
  }

  test('annulation restaure seulement le choix du jour', () {
    final t = example();
    expect(t.ajouterIdee(' A '), isFalse);
    expect(t.consignes, 'Consigne');
    expect(t.archiverIdee('D', ymd(DateTime.now())), isTrue);
    store.setCount(t, 2);
    store.setCount(t, 5);
    expect(t.suggestions.length, 3);
    store.setCount(t, 0);
    expect(t.suggestions.length, 4);
    expect(t.idees.first['etat'], 'prevue');
  });
  testWidgets('catalogue en lecture puis choix de la quatrième idée', (
    tester,
  ) async {
    final t = example();
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: Idees())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('D'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TaskLine(t, onDone: () {})),
      ),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('D'), findsNothing);
    await tester.tap(find.text('Toutes les idées (4)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('D'));
    await tester.pumpAndSettle();
    expect(t.suggestions.length, 4);
    await tester.ensureVisible(find.text('J’ai réalisé cette idée'));
    await tester.tap(find.text('J’ai réalisé cette idée'));
    await tester.pumpAndSettle();
    expect(t.idees.last['etat'], 'faite');
    expect(store.isDone(t), isTrue);
    expect(t.suggestions.length, 3);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam, deux cases donnent deux points et annulation', (
    tester,
  ) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TaskLine(t, onDone: () {})),
      ),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    for (final i in [0, 1]) {
      await tester.tap(find.byType(CheckboxListTile).at(i));
      await tester.pumpAndSettle();
    }
    expect(find.text('J’ai réalisé cette idée'), findsNothing);
    final save = find.text('Enregistrer · 2 pts');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 2);
    expect(store.unitPoints(t), 1);
    expect(t.suggestions.length, 2);
    store.setCount(t, 0);
    expect(t.suggestions.length, 4);
    await tester.pump(const Duration(seconds: 5));
  });

  Future<void> cocher(WidgetTester tester, Task t) async {
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: TaskLine(t, onDone: () {}))),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
  }

  testWidgets('face cam, une idée nouvelle : écrite, validée, un point', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    await cocher(tester, t);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'le regard  des autres');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    expect(t.idees.last['texte'], 'Le regard des autres');
    expect(t.idees.last['etat'], 'faite');
    expect(t.suggestions.length, 4);
    // Décochée : l'idée n'est pas perdue, elle rejoint la liste.
    store.setCount(t, 0);
    expect(t.suggestions.length, 5);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam, deux idées nouvelles et une piochée, puis une déjà faite', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    t.archiverIdee('D', '2026-01-01');
    await cocher(tester, t);
    await tester.enterText(find.byType(TextField), 'une première');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value, isTrue);
    // Annuler ne laisserait rien : elle n'est pas encore dans la tâche.
    expect(t.idees.length, 4);
    await tester.tap(find.text('A'));
    await tester.enterText(find.byType(TextField), 'd');
    await tester.pumpAndSettle();
    expect(find.text('Cette idée est déjà faite'), findsOneWidget);
    expect(find.text('Enregistrer · 2 pts'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'une seconde');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 3 pts'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 3);
    expect(t.suggestions.map((i) => i['texte']), ['B', 'C']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam sans plus aucune idée : on peut encore en écrire une', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    t.meta['idees'] = [];
    await cocher(tester, t);
    await tester.enterText(find.byType(TextField), 'seule');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('story, une idée nouvelle termine la tâche', (tester) async {
    final t = example();
    await cocher(tester, t);
    expect(find.text('Terminer sans archiver'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'les coulisses');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(store.isDone(t), isTrue);
    expect(t.idees.last['texte'], 'Les coulisses');
    expect(t.idees.last['etat'], 'faite');
    await tester.pump(const Duration(seconds: 5));
  });

  test('un sujet trop long se coupe entre deux mots, la suite reprend au mot entier', () {
    final i = {'texte': 'Aborder sans être lourd : les signaux à lire avant de parler · Accroche'};
    expect(sujet(i), 'Aborder sans être lourd : les signaux à lire avant de…');
    expect(ligneIdee(i), 'parler · Accroche');
  });

  testWidgets('clavier ouvert : le champ et le bouton restent à l’écran', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 892);
    addTearDown(tester.view.reset);
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    for (var i = 0; i < 15; i++) {
      t.ajouterIdee('Idée numéro $i, assez longue pour tenir sur deux lignes dans la liste');
    }
    await cocher(tester, t);
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.enterText(find.byType(TextField), 'une idée');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(find.byType(FilledButton)).dy, lessThanOrEqualTo(892 - 330));
    expect(tester.getTopLeft(find.byType(TextField)).dy, greaterThan(0));
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    await tester.pump(const Duration(seconds: 5));
  });
}
