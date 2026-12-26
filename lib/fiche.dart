import 'package:flutter/material.dart';
import 'file_idees.dart';
import 'models.dart';

List<String> puces(String texte) => texte
    .split(RegExp(r'\n|(?<=[.!?])\s+(?!»)'))
    .map((s) => s.trim().replaceFirst(RegExp(r'^(?:\d+[.)]|[-•*])\s+'), ''))
    .where((s) => s.isNotEmpty)
    .toList();

List<String> etapesIdee(Map<String, dynamic> idee, String? format) {
  final texte = (idee['texte'] as String).replaceFirst(
    RegExp(r'^Un rôle, une réplique · \d+ — '),
    '',
  );
  final ouverture = RegExp(
    r'^L’entretien impossible — (.+?\?)(.*)$',
    dotAll: true,
  ).firstMatch(texte);
  if (format == 'jeu' && ouverture != null) {
    return [
      'Joue le recruteur face à un volontaire.',
      'Dis « ${ouverture[1]} »',
      ...puces(ouverture[2]!),
    ];
  }
  final prefix = '${sujet(idee)} — ';
  return puces(
    texte.startsWith(prefix) ? texte.substring(prefix.length) : texte,
  );
}

class Fiche extends StatelessWidget {
  final Task task;
  final Map<String, dynamic>? idea;
  const Fiche(this.task, {super.key, this.idea});
  static const headings = {
    'jeu': '🎭 Défi proposé',
    'micro': '🎤 Question à poser',
    'story': '📱 Story à publier',
    'face': '🎬 Face cam à tourner',
    'youtube': '▶️ Épisode proposé',
    'montage': '✂️ Extrait à monter',
  };
  static const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  Widget liste(List<String> lines) => Column(
    children: [
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•   '),
              Expanded(
                child: Text(
                  line,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
            ],
          ),
        ),
    ],
  );
  Widget plan(Map<String, dynamic> i) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (task.meta['formatIdees'] == 'jeu')
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text('🎬 À jouer', style: label),
        ),
      if (i['texte'] != sujet(i))
        liste(etapesIdee(i, task.meta['formatIdees'])),
      if (task.meta['formatIdees'] == 'jeu' ||
          task.meta['formatIdees'] == 'micro')
        const Text(
          '🎥 Avant de filmer, demande l’accord pour la prise de vue et la diffusion.',
          style: label,
        ),
    ],
  );
  Widget volet(String title, List<Widget> children, {bool open = false}) =>
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: open,
        title: Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        children: children,
      );
  @override
  Widget build(BuildContext context) {
    if (idea != null) return plan(idea!);
    final items = task.suggestions;
    final format = task.meta['formatIdees'];
    final note = task.consignes;
    if (items.isEmpty && note.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isNotEmpty) ...[
            Text(headings[format] ?? '💡 Idée proposée', style: label),
            Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 12),
              child: Text(
                sujet(items.first),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            plan(items.first),
            if (items.length > 1)
              volet('💡 Autres idées (${items.length - 1})', [
                for (final item in items.skip(1))
                  volet(sujet(item), [plan(item)]),
              ]),
          ],
          if (note.isNotEmpty)
            volet(
              format == 'jeu' || format == 'micro'
                  ? '📋 Matériel et déroulé de la sortie'
                  : '📋 Consignes du format',
              [liste(puces(note))],
              open: items.isEmpty,
            ),
        ],
      ),
    );
  }
}
