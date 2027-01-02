// Échanger : mettre une autre tâche à la place d'une ligne de la journée, à la même heure, ce jour-là seulement. On
// choisit parmi ce qui existe déjà : ce qui revient, la musculation, le To do. Celle qui s'en va reviendra la fois
// d'après, ou retourne dans To do ; si l'autre était déjà dans la journée, les deux échangent leur heure.
// Même chose au bureau (bureau/src/lib/Echanger.svelte).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avenir.dart' show shortDay;
import 'file_idees.dart';
import 'heures.dart';
import 'huit.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'ui.dart';

const turquoise = Color(0xFF0D9488);

/// Ouvre le choix, puis fait l'échange. Dit ce qui a changé, avec de quoi revenir en arrière.
Future<void> echangerLigne(BuildContext context, ScaffoldMessengerState says, Ligne x, DateTime d) async {
  HapticFeedback.selectionClick();
  final y = await sheet<Ligne>(context, EchangeSheet(x, d));
  if (y == null) return;
  HapticFeedback.mediumImpact();
  final m = store.echanger(x, y, d);
  sayUndo(says, ditMise(m, y.nom, quand: ymd(d) == ymd(DateTime.now()) ? '' : '${shortDay(d)}, '), m.undo);
}

/// Le bouton, dans une fiche : il la referme d'abord. Rien si cette ligne ne laisse pas sa place.
class BoutonEchanger extends StatelessWidget {
  final Ligne? ligne;
  final DateTime jour;
  const BoutonEchanger(this.ligne, this.jour, {super.key});
  @override
  Widget build(BuildContext context) => ligne == null || !echangeable(ligne!, jour)
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: 'Échanger avec une autre tâche',
          visualDensity: VisualDensity.compact,
          onPressed: () {
            final says = ScaffoldMessenger.of(context);
            final ecran = Navigator.of(context, rootNavigator: true).context;
            Navigator.pop(context);
            echangerLigne(ecran, says, ligne!, jour);
          },
          icon: const Icon(Icons.swap_horiz_rounded, size: 24, color: turquoise));
}

/// Une tâche qui existe déjà, à choisir : son icône, son nom, combien d'idées elle porte, et son heure si elle est déjà
/// dans la journée. Une tâche du To do dit sa priorité.
class LigneExistante extends StatelessWidget {
  final Ligne ligne;
  final VoidCallback onTap;
  final int? heure;
  final bool echange; // les deux échangent leur heure
  const LigneExistante(this.ligne, this.onTap, {this.heure, this.echange = false, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context), t = ligne.tache;
    final petit = TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub);
    final idees = t?.suggestions.length ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          t == null ? TypeDot(ligne.sujet, size: 30) : TypeDot.of(t, size: 30),
          const SizedBox(width: 11),
          Expanded(
            child: Text(ligne.nom,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14.5, height: 1.25, fontWeight: FontWeight.w600, color: p.ink)),
          ),
          if (idees > 0)
            Semantics(
              label: '$idees idée${idees > 1 ? 's' : ''}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lightbulb_rounded, size: 17, color: Color(0xFFE9A217)),
                  const SizedBox(width: 3),
                  Text('$idees', style: petit),
                ]),
              ),
            ),
          if (heure != null) ...[
            const SizedBox(width: 10),
            Text(hm(heure!), style: petit),
            if (echange) ...[
              const SizedBox(width: 4),
              Icon(Icons.swap_horiz_rounded, semanticLabel: 'Les deux échangent leur heure', size: 18, color: p.sub),
            ],
          ] else if (t != null && !t.seRefait) ...[
            const SizedBox(width: 8),
            PrioChip(t.prio),
          ],
        ]),
      ),
    );
  }
}

class EchangeSheet extends StatelessWidget {
  final Ligne ligne;
  final DateTime jour;
  const EchangeSheet(this.ligne, this.jour, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final jours = store.journee(jour);
    final l = remplacants(jours, ligne, jour, taches: store.tasks, agenda: store.schedule);
    final auj = ymd(jour) == ymd(DateTime.now());
    final petit = TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub);

    Widget choix(Ligne y) => LigneExistante(y, () => Navigator.pop(context, y),
        heure: croisent(jours, ligne, y, jour) ? y.debut : null, echange: true);

    final todo = [for (final y in l) if (y.tache?.seRefait == false) y];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        ligne.tache == null ? TypeDot(ligne.sujet, size: 34) : TypeDot.of(ligne.tache!, size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ligne.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
            Text('${auj ? '' : '${shortDay(jour)} · '}Remplacer par', style: TextStyle(fontSize: 13.5, color: p.sub)),
          ]),
        ),
        IconButton(tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      const SizedBox(height: 8),
      if (l.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text('Aucune autre tâche à mettre ici.', style: TextStyle(fontSize: 14.5, color: p.sub))),
      for (final y in l) if (y.tache?.seRefait != false) choix(y),
      if (todo.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14, bottom: 2), child: Text('To do', style: petit)),
      for (final y in todo) choix(y),
    ]);
  }
}
