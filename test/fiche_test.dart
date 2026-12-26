import 'package:bim/fiche.dart';
import 'package:bim/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('À 375 px : un sujet et une ligne par idée, le reste à déplier', (
    tester,
  ) async {
    final task = Task(
      title: 'Défi impro',
      note: '1. Prends le micro.\n2. Teste le son.',
      meta: {
        'formatIdees': 'jeu',
        'idees': [
          {'texte': 'Deuxième jeu — Rejoue.', 'etat': 'reserve'},
          {'texte': 'Essai — Ouvre la scène. Écoute.', 'etat': 'prevue'},
          {'texte': 'Passé', 'etat': 'faite'},
        ],
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 375,
            child: SingleChildScrollView(child: Fiche(task)),
          ),
        ),
      ),
    );
    expect(find.text('Essai'), findsOneWidget);
    expect(find.text('Ouvre la scène. Écoute.'), findsOneWidget);
    expect(find.text('Deuxième jeu'), findsOneWidget);
    expect(find.text('Passé'), findsNothing);
    expect(find.text('Écoute.'), findsNothing);
    await tester.tap(find.text('Essai'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvre la scène.'), findsOneWidget);
    expect(find.text('Écoute.'), findsOneWidget);
    expect(find.text('Prends le micro.'), findsNothing);
    await tester.tap(find.text('📋 Matériel et déroulé de la sortie'));
    await tester.pumpAndSettle();
    expect(find.text('Prends le micro.'), findsOneWidget);
    expect(task.meta['idees'][1]['etat'], 'prevue');
  });
}
