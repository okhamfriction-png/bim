// Ce qu'on fait d'une tâche ouverte, en icônes : la mettre dans Today, lui prévoir un jour, la modifier.
// « Prévoir » ouvre un petit calendrier, d'aujourd'hui à la fin du mois d'après : un appui sur un jour
// l'y pose, et elle entre d'elle-même dans Today ce matin-là. Une tâche qui revient y prend un thème.
// Même chose au bureau (Gestes.svelte et Prevoir.svelte, bureau/src/lib).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avenir.dart';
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

/// Les gestes d'une tâche ouverte, en icônes. Pleine, l'icône dit que c'est déjà le cas.
class Gestes extends StatelessWidget {
  final Task task;
  final VoidCallback? onEdit; // null : elle se modifie ailleurs (une vidéo de Publier)
  const Gestes(this.task, {this.onEdit, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (!t.repeats && seDeplace(t))
        RoundAct(Icons.wb_sunny_rounded, t.pickedToday ? 'Remettre dans To do' : 'Mettre dans Today',
            p.accent, () => mettreDansToday(context, t),
            fill: t.pickedToday ? p.accent : null, size: 42),
      if (t.repeats || seDeplace(t)) ...[
        const SizedBox(width: 8),
        RoundAct(Icons.calendar_month_rounded, 'Prévoir un jour', violetAvenir, () => prevoirJour(context, t),
            fill: t.jourPose.isEmpty ? null : violetAvenir, size: 42),
      ],
      if (onEdit != null) ...[
        const SizedBox(width: 8),
        RoundAct(Icons.edit_rounded, 'Modifier la tâche', p.sub, onEdit!, size: 42),
      ],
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
  if (!await poserAvecHeure(context, t, n)) return;
  sayUndo(says, '${hm(t.heureLe(n)!)} : ${t.title}', () => _remettre(t, avant));
}

/// Où elle était : son jour, et l'heure de ce jour-là.
(String?, int?) _place(Task t) => (t.pickedOn, t.heures[t.pickedOn]);
void _remettre(Task t, (String?, int?) avant) =>
    store.poserLe(t, avant.$1 == null ? null : dateOf(avant.$1!), heure: avant.$2);

/// Choisit un jour dans le calendrier, et y pose la tâche.
Future<void> prevoirJour(BuildContext context, Task t) async {
  HapticFeedback.selectionClick();
  final says = ScaffoldMessenger.of(context);
  // La ligne peut changer de boîte pendant ce temps : le thème s'ouvre depuis l'écran, pas depuis elle.
  final ecran = Navigator.of(context, rootNavigator: true).context;
  final jour = await sheet<String>(context, JourSheet(t));
  if (jour == null) return;
  if (t.repeats) {
    if (ecran.mounted) await openTheme(ecran, t, dateOf(jour));
    return;
  }
  final avant = _place(t);
  if (jour.isEmpty) {
    store.poserLe(t, null);
  } else if (!ecran.mounted || !await poserAvecHeure(ecran, t, dateOf(jour))) {
    return;
  }
  final ou = jour.isEmpty
      ? 'To do'
      : '${t.pickedToday ? '' : '${shortDay(dateOf(jour))}, '}${hm(t.heureLe(dateOf(jour))!)}';
  sayUndo(says, '$ou : ${t.title}', () => _remettre(t, avant));
}

/// Le calendrier : le reste du mois en cours, et le mois d'après. Rend le jour choisi (aaaa-mm-jj),
/// vide pour l'en retirer.
class JourSheet extends StatelessWidget {
  final Task task;
  final DateTime? now; // les essais fixent le jour
  const JourSheet(this.task, {this.now, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task, n = now ?? DateTime.now(), today = ymd(n);
    Widget jour(DateTime? d) {
      if (d == null) return const SizedBox(height: 46);
      final k = ymd(d);
      final passe = k.compareTo(today) < 0;
      final on = t.repeats ? t.prepareeLe(d) : t.pickedOn == k && !passe;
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
        TypeDot.of(t, size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Text(t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
        ),
        if (t.jourPose.isNotEmpty)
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
