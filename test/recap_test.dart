import 'package:bim/ajout.dart';
import 'package:bim/models.dart';
import 'package:bim/recap.dart';
import 'package:bim/store.dart';
import 'package:bim/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Le petit plus du récap : il ajoute dans l'onglet qu'on regarde.
void main() {
  // Chargé hors de l'horloge simulée des essais d'écran, où ses minuteries ne finiraient jamais.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });

  Future<void> open(WidgetTester tester) async {
    store.tasks.clear();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: RecapSheet())));
  }

  testWidgets('sous les éphémères, il ajoute une tâche qui revient', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle éphémère'));
    await tester.pumpAndSettle();
    expect(find.byType(AddTaskSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lire dix pages');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    final t = store.tasks.single;
    expect(t.title, 'Lire dix pages');
    expect(t.repeatDays, [DateTime.now().weekday]);
    expect(t.meta['depuis'], ymd(DateTime.now()));
    expect(find.text('Éphémères · 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('sous les persistantes, il ajoute une tâche qui reste', (tester) async {
    await open(tester);
    await tester.tap(find.text('Persistantes · 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nouvelle persistante'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ranger la cave');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    final t = store.tasks.single;
    expect(t.repeats, isFalse);
    expect(Store.stays(t), isTrue);
    expect(find.text('Persistantes · 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('« Tous les réglages » garde les jours déjà choisis', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nouvelle éphémère'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'courir');
    final other = DateTime.now().weekday % 7 + 1;
    await tester.tap(find.bySemanticsLabel(cap(dayNames[other - 1])));
    await tester.pump();
    await tester.tap(find.text('Tous les réglages'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<TaskSheet>(find.byType(TaskSheet));
    expect(sheet.draft, 'Courir');
    expect(sheet.draftDays, [DateTime.now().weekday, other]..sort());
    (tester.state(find.byType(TaskSheet)) as dynamic).save();
    await tester.pumpAndSettle();
    expect(store.tasks.single.repeatDays, [DateTime.now().weekday, other]..sort());
    await tester.pump(const Duration(seconds: 5));
  });
}
