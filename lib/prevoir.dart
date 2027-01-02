// Ce qu'on fait d'une tâche ouverte, en icônes : la mettre dans Today, lui prévoir un jour, la modifier.
// « Prévoir » ouvre un petit calendrier, d'aujourd'hui à la fin du mois d'après : un appui sur un jour
// l'y pose à une heure, et elle entre d'elle-même dans Today ce matin-là. Une tâche qui revient y prend aussi un
// thème. « Passer à demain » fait la même chose en un geste, et « Échanger » met une autre tâche à sa place. Dans Today, chaque ligne porte ce calendrier au bout,
// blocs fixes compris : il la met un autre jour, cette fois-ci seulement.
// Même chose au bureau (Gestes.svelte, Deplacer.svelte et Prevoir.svelte, bureau/src/lib).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avenir.dart';
import 'echanger.dart';
import 'evenement.dart';
import 'google.dart';
import 'heures.dart';
import 'huit.dart';
import 'models.dart';
import 'screens.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'ui.dart';

const violetAvenir = Color(0xFF8B5CF6);

/// Le dernier jour qu'on peut prévoir : la fin du mois d'après.
DateTime finAvenir([DateTime? now]) {
  final n = now ?? DateTime.now();
  return DateTime(n.year, n.month + 2, 0);
}

/// Un mois du calendrier : ses semaines, de lundi à dimanche ; null là où le jour est d'un autre mois.
/// Celles qui sont déjà passées n'y sont pas.
class Mois {
  final DateTime premier;
  final List<List<DateTime?>> semaines;
  const Mois(this.premier, this.semaines);
}

/// Le mois en cours et le suivant.
List<Mois> moisAvenir([DateTime? now]) {
  final n = now ?? DateTime.now();
  final lundi = DateTime(n.year, n.month, n.day - (n.weekday - 1));
  return [
    for (var i = 0; i < 2; i++)
      () {
        final m = DateTime(n.year, n.month + i);
        final fin = DateTime(m.year, m.month + 1, 0);
        return Mois(m, [
          for (var d = DateTime(m.year, m.month, 2 - m.weekday);
              !d.isAfter(fin);
              d = DateTime(d.year, d.month, d.day + 7))
            if (!d.isBefore(lundi))
              [
                for (var j = 0; j < 7; j++)
                  () {
                    final x = DateTime(d.year, d.month, d.day + j);
                    return x.month == m.month ? x : null;
                  }()
              ]
        ]);
      }()
  ];
}

/// Posée un jour à venir, elle attend dans To do : son jour se lit sur sa ligne.
class JourPose extends StatelessWidget {
  final Task task;
  const JourPose(this.task, {super.key});
  @override
  Widget build(BuildContext context) => task.jourPose.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(shortDay(dateOf(task.jourPose)),
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w800, color: Pal.of(context).sub)),
        );
}

/// Peut-on lui choisir un jour ? Un appel ou une échéance du jour sont dans Today d'office.
bool seDeplace(Task t) => !t.call && !Store.pressing(t);

/// Est-elle encore à faire aujourd'hui ? Alors elle peut passer à demain.
bool resteAujourdhui(Task t) {
  final n = DateTime.now();
  return t.repeats ? t.dueOn(n, kids: store.kidsOn(n)) && !store.isDone(t, n) : t.pickedToday && seDeplace(t);
}

/// Met une autre tâche à sa place dans Today (echanger.dart).
Future<void> echangerTache(BuildContext context, Task t) async {
  final n = DateTime.now();
  final x = store.journee(n).where((x) => x.tache?.id == t.id).firstOrNull;
  if (x == null) return;
  // Sa ligne s'en va pendant ce temps : tout s'ouvre depuis l'écran, pas depuis elle.
  await echangerLigne(Navigator.of(context, rootNavigator: true).context, ScaffoldMessenger.of(context), x, n);
}

/// Les gestes d'une tâche ouverte, en icônes. Pleine, l'icône dit que c'est déjà le cas.
class Gestes extends StatelessWidget {
  final Task task;
  final VoidCallback? onEdit; // null : elle se modifie ailleurs (une vidéo de Publier)
  final bool calendrier; // faux : sa ligne le porte déjà, dans la journée
  const Gestes(this.task, {this.onEdit, this.calendrier = true, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task;
    return Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
      if (!t.repeats && seDeplace(t))
        RoundAct(Icons.wb_sunny_rounded, t.pickedToday ? 'Remettre dans To do' : 'Mettre dans Today',
            p.accent, () => mettreDansToday(context, t),
            fill: t.pickedToday ? p.accent : null, size: 42),
      if (resteAujourdhui(t))
        RoundAct(Icons.arrow_forward_rounded, 'Passer à demain', const Color(0xFF0EA5E9),
            () => passerADemain(context, t), size: 42),
      if (resteAujourdhui(t))
        RoundAct(Icons.swap_horiz_rounded, 'Échanger avec une autre tâche', turquoise, () => echangerTache(context, t),
            size: 42),
      if (calendrier && (t.repeats || seDeplace(t)))
        RoundAct(Icons.calendar_month_rounded, 'Prévoir un jour', violetAvenir, () => prevoirJour(context, t),
            fill: t.jourPose.isEmpty ? null : violetAvenir, size: 42),
      if (onEdit != null) RoundAct(Icons.edit_rounded, 'Modifier la tâche', p.sub, onEdit!, size: 42),
    ]);
  }
}

/// La ligne change de boîte : on dit où elle est partie, avec de quoi revenir en arrière. Dans la journée, elle prend une heure.
Future<void> mettreDansToday(BuildContext context, Task t) async {
  HapticFeedback.selectionClick();
  final says = ScaffoldMessenger.of(context);
  final n = DateTime.now(), avant = _place(t);
  if (t.pickedToday) {
    store.poserLe(t, null);
    return sayUndo(says, 'To do : ${t.title}', () => _remettre(t, avant));
  }
  final m = await (t.seRefait ? ouvrirPrevoir(context, t, n) : poserAvecHeure(context, t, n));
  if (m != null) sayUndo(says, ditMise(m, t.title), m.undo);
}

/// De Today à demain, avec son heure et son thème.
Future<void> passerADemain(BuildContext context, Task t) {
  HapticFeedback.selectionClick();
  final n = DateTime.now();
  return mettreUnJour(Navigator.of(context, rootNavigator: true).context, ScaffoldMessenger.of(context), t,
      DateTime(n.year, n.month, n.day + 1), quitte: true);
}

/// La met un jour choisi : son heure, et son thème si elle se refait. `heure` : celle qu'il a déjà touchée.
Future<void> mettreUnJour(BuildContext context, ScaffoldMessengerState says, Task t, DateTime d,
    {bool quitte = false, int? heure}) async {
  final m = await (t.seRefait
      ? ouvrirPrevoir(context, t, d, quitte: quitte, heure: heure)
      : poserAvecHeure(context, t, d, heure: heure));
  if (m == null) return;
  final auj = ymd(d) == ymd(DateTime.now());
  sayUndo(says, ditMise(m, t.title, quand: auj ? '' : '${shortDay(d)}, '), m.undo);
}

/// Met dans la journée quelque chose qui existe déjà (le « + » de Today) : une tâche avec ses idées, une du To do, ou
/// une activité de l'agenda.
Future<void> mettreLigne(BuildContext context, ScaffoldMessengerState says, Ligne y, DateTime d, {int? heure}) async {
  if (y.tache case final t?) return mettreUnJour(context, says, t, d, heure: heure);
  if (store.journee(d).any((x) => x.cle == y.cle)) return reglerHeure(context, y, d, heure: heure);
  final r = await sheet<Reglage>(context, HeureSheet(y, d, pose: true, heure: heure), fixe: true);
  if (r == null) return;
  final m = store.ajouterBloc(y, d, r.heure, duree: r.duree);
  sayUndo(says, ditMise(m, y.nom), m.undo);
}

/// Où elle était : son jour, et l'heure de ce jour-là.
(String?, int?) _place(Task t) => (t.pickedOn, t.heures[t.pickedOn]);
void _remettre(Task t, (String?, int?) avant) =>
    store.poserLe(t, avant.$1 == null ? null : dateOf(avant.$1!), heure: avant.$2);

/// Choisit un jour dans le calendrier, et l'y déplace : encore à faire aujourd'hui, elle quitte Today.
Future<void> prevoirJour(BuildContext context, Task t) async {
  HapticFeedback.selectionClick();
  final says = ScaffoldMessenger.of(context);
  // La ligne peut changer de boîte pendant ce temps : le thème s'ouvre depuis l'écran, pas depuis elle.
  final ecran = Navigator.of(context, rootNavigator: true).context;
  final jour = await sheet<String>(context, JourSheet(aPlacer(t, DateTime.now())));
  if (jour == null) return;
  if (jour.isEmpty) {
    final avant = _place(t);
    store.poserLe(t, null);
    return sayUndo(says, 'To do : ${t.title}', () => _remettre(t, avant));
  }
  if (ecran.mounted) await mettreUnJour(ecran, says, t, dateOf(jour), quitte: true);
}

/// Peut-on mettre cette ligne un autre jour ? Un repère ne se déplace pas ; un événement Google, seulement si on peut
/// le modifier.
bool ligneSeDeplace(Ligne x) => switch (x.sorte) {
      Sorte.tache => x.tache!.repeats || seDeplace(x.tache!),
      Sorte.google => agendas.edits(x.fiche!),
      Sorte.repere => false,
      Sorte.bloc || Sorte.date || Sorte.rappel => true,
    };

/// Met une ligne de la journée un autre jour, cette fois-ci seulement : son créneau habituel et ses autres jours ne
/// bougent pas.
Future<void> deplacerLigne(BuildContext context, Ligne x) async {
  if (x.tache != null) return prevoirJour(context, x.tache!);
  HapticFeedback.selectionClick();
  if (x.sorte == Sorte.google) return openEvent(context, event: x.fiche);
  final says = ScaffoldMessenger.of(context);
  final ecran = Navigator.of(context, rootNavigator: true).context;
  final jour = await sheet<String>(context, JourSheet(x));
  if (jour == null || !ecran.mounted) return;
  final d = dateOf(jour);
  final r = await sheet<Reglage>(ecran, HeureSheet(x, d, pose: true), fixe: true);
  if (r == null) return;
  final m = store.deplacer(x, d, r.heure, duree: r.duree, travail: r.travail);
  sayUndo(says, ditMise(m, x.nom, quand: jour == ymd(DateTime.now()) ? '' : '${shortDay(d)}, '), m.undo);
}

/// Le calendrier au bout d'une ligne de Today. Là où il ne peut rien, sa place reste vide.
class AutreJour extends StatelessWidget {
  final Ligne ligne;
  const AutreJour(this.ligne, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 38,
        height: 40,
        child: !ligneSeDeplace(ligne)
            ? null
            : IconButton(
                tooltip: 'Mettre un autre jour',
                onPressed: () => deplacerLigne(context, ligne),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 38, height: 40),
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                icon: Icon(Icons.calendar_month_rounded, size: 20, color: Pal.of(context).sub)),
      );
}

/// Le calendrier : le reste du mois en cours, et le mois d'après, pour une tâche ou une ligne de la journée. Rend le
/// jour choisi (aaaa-mm-jj), vide pour l'en retirer.
class JourSheet extends StatelessWidget {
  final Ligne ligne;
  final DateTime? now; // les essais fixent le jour
  const JourSheet(this.ligne, {this.now, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = ligne.tache, n = now ?? DateTime.now(), today = ymd(n);
    Widget jour(DateTime? d) {
      if (d == null) return const SizedBox(height: 46);
      final k = ymd(d);
      final passe = k.compareTo(today) < 0;
      final on = t != null && (t.repeats ? t.prepareeLe(d) : t.pickedOn == k && !passe);
      return Semantics(
        button: !passe,
        enabled: !passe,
        selected: on,
        label: longDate(d),
        excludeSemantics: true,
        child: InkResponse(
          key: ValueKey(k),
          radius: 24,
          onTap: passe ? null : () => Navigator.pop(context, k),
          child: SizedBox(
            height: 46,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? violetAvenir : null,
                    border: k == today && !on ? Border.all(color: p.accent, width: 1.8) : null),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const SizedBox(height: 5),
                  Text('${d.day}',
                      style: TextStyle(
                          fontSize: 15.5,
                          height: 1.15,
                          fontWeight: on || k == today ? FontWeight.w900 : FontWeight.w600,
                          color: on ? Colors.white : (passe ? p.line : p.ink))),
                  // Le même point que dans « À venir » : ce jour a déjà quelque chose de choisi.
                  Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                          color: !passe && store.prepare(d)
                              ? (on ? Colors.white : const Color(0xFFE9A217))
                              : Colors.transparent,
                          shape: BoxShape.circle)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        t == null ? TypeDot(ligne.sujet, size: 34) : TypeDot.of(t, size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Text(ligne.nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
        ),
        if (t != null && t.jourPose.isNotEmpty)
          IconButton(
              tooltip: 'Retirer de ce jour',
              onPressed: () => Navigator.pop(context, ''),
              icon: Icon(Icons.event_busy_rounded, color: prioColors[0])),
        IconButton(
            tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      for (final (i, m) in moisAvenir(n).indexed) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
          child: Text(cap(monthNames[m.premier.month - 1]),
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: p.ink)),
        ),
        // Les mêmes colonnes pour les deux mois : leurs lettres se lisent une fois.
        if (i == 0)
          Row(children: [
            for (final l in dayLetters)
              Expanded(
                  child: Text(l,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.sub))),
            const SizedBox(width: 24),
          ]),
        for (final s in m.semaines)
          Row(children: [
            for (final d in s) Expanded(child: jour(d)),
            // Avec ou sans les enfants : ça se lit au bout de la semaine.
            SizedBox(width: 24, child: _semaine(s.firstWhere((d) => d != null)!)),
          ]),
      ],
    ]);
  }

  Widget _semaine(DateTime d) {
    final w = store.schedule.weekOf(d);
    return Tooltip(
      message: store.schedule.nameOf(w),
      child: Icon(store.kidsOn(d) ? Icons.family_restroom_rounded : Icons.self_improvement_rounded,
          size: 18, color: weekColor(w)),
    );
  }
}
