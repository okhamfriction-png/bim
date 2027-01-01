import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'avenir.dart' show shortDay;
import 'file_idees.dart';
import 'genres_idees.dart';
import 'idees.dart' show SujetIdee;
import 'models.dart';
import 'themes.dart';
import 'trame.dart';
import 'ui.dart';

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

/// Où en est une idée : tournée tel jour, prévue tel jour, sa trame. Vide le plus souvent.
String etatIdee(Map<String, dynamic> i, Task t, {bool avecJour = true}) {
  if (i['etat'] == 'faite') {
    final j = i['realiseeLe'];
    return j == null ? '' : 'Faite le ${shortDay(dateOf(j)).toLowerCase()}';
  }
  final jour = avecJour ? t.themePrevu('${i['texte']}') : null;
  return [
    if (jour != null)
      ymd(jour) == ymd(DateTime.now()) ? 'Prévue aujourd’hui' : 'Prévue ${shortDay(jour).toLowerCase()}',
    if (aTrame(i, t) && trameDite(i).isNotEmpty) trameDite(i),
  ].join(' · ');
}

/// La ligne grise sous le sujet d'une idée : où elle en est, sinon la suite de son texte ; null si l'idée
/// tient dans son sujet.
Widget? sousIdee(BuildContext context, Map<String, dynamic> idee, Task tache, {bool avecJour = true}) {
  final etat = etatIdee(idee, tache, avecJour: avecJour), ligne = etat.isEmpty ? ligneIdee(idee) : etat;
  return ligne.isEmpty
      ? null
      : Text(
          ligne,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
}

/// Au bout d'une idée : l'archiver, ou la ressortir des archives.
class BoutonRanger extends StatelessWidget {
  final bool archivee;
  final VoidCallback onTap;
  const BoutonRanger(this.onTap, {this.archivee = false, super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: archivee ? 'Remettre dans les idées' : 'Archiver',
    onPressed: () {
      HapticFeedback.mediumImpact();
      onTap();
    },
    icon: Icon(archivee ? Icons.unarchive_rounded : Icons.archive_rounded, size: 21, color: Pal.of(context).sub),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
  );
}

/// Une tâche de contenu dépliée : ses idées, un sujet et une ligne chacune. Le détail d'une idée et
/// les consignes du format sont là, repliés.
class Fiche extends StatelessWidget {
  final Task task;
  final Map<String, dynamic>? idea;
  const Fiche(this.task, {super.key, this.idea});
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
  Widget plan(BuildContext context, Map<String, dynamic> i) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (task.meta['formatIdees'] == 'jeu')
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text('À jouer', style: label),
        ),
      if (i['texte'] != sujet(i))
        liste(etapesIdee(i, task.meta['formatIdees'])),
      if (aTrame(i, task)) Padding(padding: const EdgeInsets.only(top: 6), child: TrameLue(task, i)),
      if (task.meta['formatIdees'] == 'jeu' ||
          task.meta['formatIdees'] == 'micro')
        const Text(
          'Avant de filmer, demande l’accord pour la prise de vue et la diffusion.',
          style: label,
        ),
    ],
  );
  Widget ligne(BuildContext context, Map<String, dynamic> i) => ExpansionTile(
    key: ValueKey((task.id, i['texte'])),
    tilePadding: EdgeInsets.zero,
    dense: true,
    title: SujetIdee(i, task, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
    subtitle: sousIdee(context, i, task),
    trailing: BoutonRanger(() =>
        sayUndo(ScaffoldMessenger.of(context), 'Idée archivée', rangerIdee(task, i))),
    children: [plan(context, i)],
  );
  Widget volet(IconData icon, String title, List<Widget> children, {bool open = false}) =>
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: open,
        title: Row(children: [
          Icon(icon, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        children: children,
      );
  @override
  Widget build(BuildContext context) {
    if (idea != null) return plan(context, idea!);
    final items = task.suggestionsLe(DateTime.now());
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
          for (final i in items.take(3)) ligne(context, i),
          if (items.length > 3)
            volet(Icons.lightbulb_rounded, 'Autres idées (${items.length - 3})', [
              for (final i in items.skip(3)) ligne(context, i),
            ]),
          if (note.isNotEmpty)
            volet(
              Icons.checklist_rounded,
              format == 'jeu' || format == 'micro'
                  ? 'Matériel et déroulé de la sortie'
                  : 'Consignes du format',
              [liste(puces(note))],
              open: items.isEmpty,
            ),
        ],
      ),
    );
  }
}
