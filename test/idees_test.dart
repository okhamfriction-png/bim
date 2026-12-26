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
}
