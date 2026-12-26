import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bim/tournage.dart';

void main() {
  testWidgets('Lecture en tournage et retour sans modifier le script', (
    t,
  ) async {
    const texte =
        'HOOK\nPourquoi ?\n\nLE CHAT DANS LE FOUR\nLe détail\n\nET\nUne scène\n\nMAIS\nLa peur\n\nDONC\nJe joue\n\nTRANSMISSION\nEssaie\n\nRÉSOLUTION\nLa réponse';
    expect(tempsTournage(texte).length, 7);
    expect(tempsTournage('Sans titre').single.$2, 'Sans titre');
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => ouvrirCamera(c, 'Test', texte),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Ouvrir'));
    await t.pumpAndSettle();
    expect(find.text('Le détail'), findsOneWidget);
    expect(find.text('La réponse'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
  });
}
