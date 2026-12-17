// Le récap : tout ce qui est programmé, à un appui du bouton en haut à droite. Deux onglets : ce
// qui revient (les éphémères, une ligne chacune, avec ses jours qu'on change d'un appui) et ce
// qui reste tant que ce n'est pas fait (les persistantes, avec leur date limite).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'store.dart';
import 'tout.dart';
import 'types.dart';
import 'ui.dart';

Future<void> openRecap(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pal.of(context).card,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => const RecapSheet(),
    );

class RecapSheet extends StatefulWidget {
  const RecapSheet({super.key});
  @override
  State<RecapSheet> createState() => _RecapSheetState();
}

class _RecapSheetState extends State<RecapSheet> {
  String tab = 'e'; // 'e' : éphémères, 'p' : persistantes
  // L'ordre à l'ouverture : changer un jour ne fait pas sauter la ligne sous le doigt.
  List<String>? order;

  static const kidsColor = Color(0xFFEC4899);

  /// « Aujourd'hui », « Demain », « Sam. 19 déc. ».
  String when(DateTime d) {
    final n = DateTime.now();
    if (ymd(d) == ymd(n)) return 'Aujourd\'hui';
    if (ymd(d) == ymd(DateTime(n.year, n.month, n.day + 1))) return 'Demain';
    return '${cap(dayNames[d.weekday - 1].substring(0, 3))}. ${d.day} ${shortMonths[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        final live = store.tasks.where((t) => !t.deleted).toList();
        // Celles qui reviennent, la prochaine d'abord ; sans date à venir, tout à la fin.
        final back = [for (final t in live) if (t.repeats) (t, store.nextDue(t))]
          ..sort((a, b) {
            if (a.$2 == null || b.$2 == null) {
              return a.$2 == b.$2 ? a.$1.title.compareTo(b.$1.title) : (a.$2 == null ? 1 : -1);
            }
            final c = a.$2!.compareTo(b.$2!);
            return c != 0 ? c : a.$1.rank.compareTo(b.$1.rank);
          });
        final at = order ??= [for (final (t, _) in back) t.id];
        int place(Task t) => at.contains(t.id) ? at.indexOf(t.id) : at.length;
        back.sort((a, b) => place(a.$1).compareTo(place(b.$1)));
        // Celles qui restent, dans l'ordre de l'ordre du jour : datées d'abord.
        final stay = store.todayTasks().where((t) => !t.repeats).toList();
        final dated = stay.where((t) => t.runs).toList()
          ..sort((a, b) => a.deadline.compareTo(b.deadline));
        final free = stay.where((t) => !t.runs && !t.parked).toList();
        final parked = stay.where((t) => !t.runs && t.parked).toList();
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .8,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Text('Récap',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Segmented({
                  'e': 'Éphémères · ${back.length}',
                  'p': 'Persistantes · ${stay.length}',
                }, tab, (v) => setState(() => tab = v), expand: true),
              ),
              Expanded(
                child: ListView(
                  key: ValueKey(tab),
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  children: tab == 'e'
                      ? [
                          if (back.isEmpty) _none(p, 'Aucune tâche ne revient.'),
                          for (final (t, d) in back) _back(p, t, d),
                        ]
                      : [
                          if (stay.isEmpty) _none(p, 'Rien en attente.'),
                          if (dated.isNotEmpty) _head(p, 'Avec une date'),
                          for (final t in dated) _stay(p, t),
                          if (free.isNotEmpty) _head(p, 'Sans date'),
                          for (final t in free) _stay(p, t),
                          if (parked.isNotEmpty) _head(p, 'Parking'),
                          for (final t in parked) _stay(p, t),
                        ],
                ),
              ),
            ]),
          ),
        );
      });

  Widget _none(Pal p, String s) => Padding(
      padding: const EdgeInsets.all(12),
      child: Text(s, style: TextStyle(fontSize: 14.5, color: p.sub)));

  Widget _head(Pal p, String s) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
      child: Text(s,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub)));

  Widget _card(Pal p, List<Widget> children) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  /// Le nom d'une tâche ; un appui ouvre sa fiche, pour tout régler.
  Widget _name(Pal p, Task t) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => sheet(context, TaskSheet(task: t)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              TypeDot(typeOf(t), size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15, height: 1.2, fontWeight: FontWeight.w700, color: p.ink)),
              ),
            ]),
          ),
        ),
      );

  Widget _tune(Pal p, Task t) => IconButton(
      onPressed: () => sheet(context, TaskSheet(task: t)),
      tooltip: 'Tout régler',
      visualDensity: VisualDensity.compact,
      icon: Icon(Icons.tune_rounded, size: 20, color: p.sub));

  /// Une tâche qui revient : son prochain passage, et ses jours, qu'on change d'un appui.
  Widget _back(Pal p, Task t, DateTime? next) {
    final c = typeColor(typeOf(t));
    return _card(p, [
      Row(children: [
        _name(p, t),
        const SizedBox(width: 8),
        Text(next == null ? 'Plus de date' : when(next),
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: next == null ? prioColors[1] : p.sub)),
        _tune(p, t),
      ]),
      if (t.repeat == 'jours') ...[
        const SizedBox(height: 4),
        _days(p, t.repeatDays, c, (d) => store.flipDay(t, d),
            icon: t.splitsOnKids ? Icons.self_improvement_rounded : null),
        if (t.splitsOnKids) ...[
          const SizedBox(height: 6),
          _days(p, t.repeatKidDays, kidsColor, (d) => store.flipDay(t, d, kids: true),
              icon: Icons.family_restroom_rounded),
        ],
        const SizedBox(height: 2),
      ] else
        Padding(
          padding: const EdgeInsets.fromLTRB(38, 0, 6, 4),
          child: Text(cap(t.repeatLabel), style: TextStyle(fontSize: 13, color: p.sub)),
        ),
    ]);
  }

  /// Les sept jours ; l'icône dit de quelles semaines, quand elles diffèrent.
  Widget _days(Pal p, List<int> on, Color c, ValueChanged<int> flip, {IconData? icon}) =>
      Row(children: [
        SizedBox(
            width: 32, child: icon == null ? null : Icon(icon, size: 19, color: c)),
        for (var i = 1; i <= 7; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: on.contains(i),
              label: cap(dayNames[i - 1]),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  flip(i);
                },
                child: Container(
                  height: 36,
                  margin: const EdgeInsets.only(right: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on.contains(i) ? c.withValues(alpha: .18) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: on.contains(i) ? c : p.line, width: 1.5),
                  ),
                  child: ExcludeSemantics(
                    child: Text(dayLetters[i - 1],
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: on.contains(i) ? p.ink : p.sub)),
                  ),
                ),
              ),
            ),
          ),
      ]);

  /// Une tâche qui reste : sa date limite, et le soleil qui la met dans Today.
  Widget _stay(Pal p, Task t) {
    final forced = t.call || Store.pressing(t); // dans Today d'office
    final today = !Store.stays(t);
    return _card(p, [
      Row(children: [
        _name(p, t),
        const SizedBox(width: 6),
        InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => _pickDate(t),
          onLongPress: t.runs ? () => store.setDeadline(t, '') : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: t.runs
                ? DeadlineChip(t)
                : Tooltip(
                    message: 'Choisir une date limite',
                    child: Icon(Icons.event_rounded, size: 21, color: p.sub)),
          ),
        ),
        IconButton(
            onPressed: forced
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    store.toggleToday(t);
                  },
            tooltip: today ? 'Dans Today' : 'Mettre dans Today',
            visualDensity: VisualDensity.compact,
            icon: Icon(today ? Icons.wb_sunny_rounded : Icons.wb_sunny_outlined,
                size: 21, color: today ? p.accent : p.sub)),
      ]),
    ]);
  }

  Future<void> _pickDate(Task t) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      helpText: 'À faire avant',
      initialDate: t.runs ? dateOf(t.deadline) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d != null) store.setDeadline(t, ymd(d));
  }
}
