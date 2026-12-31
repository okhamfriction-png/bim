// La corbeille : d'une tâche ouverte, ou d'une ligne de la journée dont on règle l'heure. Pas aujourd'hui, ou
// plus du tout. Deux gestes plutôt qu'un : un appui au mauvais endroit ne doit rien supprimer.
// Même chose au bureau (bureau/src/lib/Corbeille.svelte, choix dans journee.js).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'heures.dart';
import 'models.dart';
import 'store.dart';
import 'ui.dart';

/// Un choix de la corbeille, ce qu'on en dit après, et de quoi revenir en arrière.
typedef Depart = ({IconData icon, String label, bool rouge, String dit, VoidCallback Function() faire});

String _pas(DateTime d) => ymd(d) == ymd(DateTime.now()) ? 'Pas aujourd\'hui' : 'Pas ce jour-là';

/// Ce qu'on peut faire partir d'une tâche, ce jour-là.
List<Depart> departsTache(Task t, DateTime d) {
  final jour = ymd(d);
  final saute = jour == ymd(DateTime.now())
      ? store.canSkip(t)
      : t.repeats || t.pickedOn == jour || t.deadline == jour;
  return [
    if (saute)
      (
        icon: Icons.event_busy_rounded,
        label: _pas(d),
        rouge: false,
        dit: '${_pas(d)} : ${t.title}',
        faire: () => store.retirerDu(t, d)
      ),
    (
      icon: Icons.delete_outline_rounded,
      label: t.repeats ? 'Supprimer pour de bon' : 'Supprimer',
      rouge: true,
      dit: 'Supprimée : ${t.title}',
      faire: () {
        store.remove(t);
        return () => store.putBack(t);
      }
    ),
  ];
}

/// La même chose pour une ligne de la journée. Une date qui en a d'autres du même nom devant elle (« Réveil »,
/// jour après jour) part seule ou avec elles. Un bloc et un événement Google ont leur corbeille dans leur fiche ;
/// ce qui est fait est dans l'historique.
List<Depart> departsLigne(Ligne x, DateTime d) {
  if (x.faite) return const [];
  switch (x.sorte) {
    case Sorte.tache:
      return departsTache(x.tache!, d);
    case Sorte.rappel:
      return [
        (
          icon: Icons.delete_outline_rounded,
          label: '${x.fiche!['repeat'] ?? ''}'.isEmpty ? 'Supprimer' : 'Supprimer pour de bon',
          rouge: true,
          dit: 'Supprimé : ${x.nom}',
          faire: () {
            final avant = Map<String, dynamic>.from(x.fiche!);
            store.removeReminder(x.fiche!);
            return () => store.remettreRappel(avant);
          }
        ),
      ];
    case Sorte.date:
      final meme = store.datesPareilles(x.fiche!);
      return [
        (
          icon: Icons.event_busy_rounded,
          label: _pas(d),
          rouge: false,
          dit: '${_pas(d)} : ${x.nom}',
          faire: () => store.retirerDates([x.fiche!])
        ),
        if (meme.length > 1)
          (
            icon: Icons.delete_sweep_rounded,
            label: 'Les ${meme.length} « ${x.nom} » à venir',
            rouge: true,
            dit: '${meme.length} « ${x.nom} » retirés',
            faire: () => store.retirerDates(meme)
          ),
      ];
    case Sorte.bloc || Sorte.repere || Sorte.google:
      return const [];
  }
}

class Corbeille extends StatelessWidget {
  final List<Depart> choix;

  /// Avant de faire partir la ligne : refermer sa fiche.
  final VoidCallback? avant;
  const Corbeille(this.choix, {this.avant, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return PopupMenuButton<Depart>(
      tooltip: 'Supprimer',
      position: PopupMenuPosition.under,
      color: p.card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.line)),
      padding: EdgeInsets.zero,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      icon: Icon(Icons.delete_outline_rounded, size: 22, color: p.sub),
      itemBuilder: (_) => [
        for (final c in choix)
          PopupMenuItem(
              value: c,
              child: Row(children: [
                Icon(c.icon, size: 20, color: c.rouge ? prioColors[0] : p.ink),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(c.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700, color: c.rouge ? prioColors[0] : p.ink)),
                ),
              ])),
      ],
      onSelected: (c) {
        HapticFeedback.mediumImpact();
        // La ligne s'en va : on garde de quoi le dire après.
        final says = ScaffoldMessenger.of(context);
        avant?.call();
        sayUndo(says, c.dit, c.faire());
      },
    );
  }
}

/// La corbeille à droite d'une tâche ouverte.
class TaskBin extends StatelessWidget {
  final Task task;
  const TaskBin(this.task, {super.key});
  @override
  Widget build(BuildContext context) => Corbeille(departsTache(task, DateTime.now()));
}
