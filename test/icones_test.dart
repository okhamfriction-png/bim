// Une icône dit de quoi il s'agit : mêmes cas que bureau/icones.test.mjs (mcp/essais/icones.json).
import 'dart:convert';
import 'dart:io';

import 'package:bim/icones.dart';
import 'package:bim/models.dart';
import 'package:bim/types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final j = jsonDecode(File('mcp/essais/icones.json').readAsStringSync()) as Map;
  final cas = j['titres'] as Map;
  for (final e in cas.entries) {
    test('« ${e.key} » → ${e.value}', () => expect(guessLook(e.key as String), e.value));
  }

  test('jamais deux sujets avec la même icône et la même couleur', () {
    final seen = {for (final l in looks.values) (l.$2.codePoint, l.$2.fontFamily, l.$3)};
    expect(seen.length, looks.length);
  });

  test('chaque type, chaque genre et chaque règle a son icône', () {
    expect(looks.keys, containsAll(taskTypes.keys));
    expect(looks.keys, containsAll({for (final (k, _) in lookRules) k}));
    expect(reminderGenres.keys.toSet(), genreOrder.toSet());
  });

  for (final [nom, t, attendu] in j['taches'] as List) {
    test('une tâche, $nom → $attendu', () => expect(
        lookOf(Task(title: t['title'], domain: t['domain'], meta: {...t['meta']})), attendu));
  }

  test('un rappel, un événement, un bloc : leur genre, sinon leur nom', () {
    for (final [e, k] in j['rappels'] as List) {
      expect(reminderLook({...e}), (lookIcon(k), lookColor(k)), reason: '$e');
    }
    for (final [titre, k] in j['evenements'] as List) {
      expect(eventKey(titre), k);
    }
    for (final [nom, k] in j['blocs'] as List) {
      expect(blockKey(nom), k);
    }
  });

  test('un événement sans sujet garde la couleur de son agenda', () {
    const agenda = Color(0xFF123456);
    expect(eventLook('Machin', agenda), (Icons.event_rounded, agenda));
    expect(eventLook('🎭 Machin', agenda).$1, Icons.theater_comedy_rounded);
    expect(eventLook('Muscu', agenda).$1, Icons.fitness_center_rounded);
  });
}
