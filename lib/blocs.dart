// Blocs fixes de l'agenda : un appui sur un bloc l'ouvre. On change son nom, ses heures, ses jours
// et ses semaines ; on le retire un jour, on le supprime, lui ou tous ceux du même nom d'un coup.
import 'package:flutter/material.dart';

import 'echanger.dart';
import 'heures.dart';
import 'models.dart';
import 'screens.dart';
import 'store.dart';
import 'types.dart';
import 'ui.dart';

void openBlock(BuildContext context, Block b, {Occ? occ}) =>
    sheet(context, BlockSheet(b, occ: occ));

/// « toutes les semaines », « semaines avec enfants ».
String weekSay(String w) =>
    w == '*' ? 'toutes les semaines' : 'semaines ${store.schedule.nameOf(w).toLowerCase()}';

class BlockSheet extends StatefulWidget {
  final Block block;
  final Occ? occ; // le jour touché dans l'agenda, s'il y en a un
  const BlockSheet(this.block, {this.occ, super.key});
  @override
  State<BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<BlockSheet> {
  late final name = TextEditingController(text: widget.block.label);
  late int start = widget.block.start, end = widget.block.end;
  late List<int> days = widget.block.days.toList();
  late String week = widget.block.week;

  Block get b => widget.block;

  /// Sa ligne ce jour-là, ou celle de la tâche à qui il donne son heure. Un jour passé ne change plus.
  late final Ligne? ligne = () {
    final o = widget.occ;
    return o == null || o.date.compareTo(ymd(DateTime.now())) < 0
        ? null
        : store.journee(dateOf(o.date)).where((x) => x.bloc?.key == o.key).firstOrNull;
  }();
  bool get ok => name.text.trim().isNotEmpty && days.isNotEmpty && (!b.fixed || end > start);

  Future<void> pick(bool first) async {
    final m = first ? start : end;
    final t = await showTimePicker(
        context: context,
        helpText: first ? 'Début du bloc' : 'Fin du bloc',
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t == null) return;
    setState(() {
      final v = t.hour * 60 + t.minute;
      if (first) {
        end = (end + v - start).clamp(v + 15, 24 * 60); // la durée suit le début
        start = v;
      } else {
        end = v;
      }
    });
  }

  void flip(int d) => setState(() {
        if (days.contains(d)) {
          if (days.length > 1) days.remove(d); // il en faut au moins un : sinon, c'est supprimer
        } else {
          days = (days..add(d))..sort();
        }
      });

  void save() {
    if (!ok) return;
    store.saveBlock(b, label: name.text, start: start, end: end, days: days, week: week);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('« ${b.label} » : ${daysSay(b.days)}, ${weekSay(b.week)}'),
          duration: const Duration(seconds: 3)));
  }

  Future<void> remove() async {
    final p = Pal.of(context);
    final o = widget.occ;
    final same = store.blocksNamed(b.label);
    final red = prioColors[0];
    Widget option(BuildContext c, String value, IconData icon, String title, String sub,
            {Color? color}) =>
        ListTile(
          leading: Icon(icon, color: color ?? p.ink),
          title: Text(title,
              style: TextStyle(fontWeight: FontWeight.w800, color: color ?? p.ink)),
          subtitle: Text(sub, style: TextStyle(color: p.sub)),
          onTap: () => Navigator.pop(c, value),
        );
    final what = b.fixed ? 'bloc' : 'repère';
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.card,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Text('Supprimer « ${b.label} »',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
          ),
          if (o != null)
            option(c, 'jour', Icons.event_busy_rounded,
                'Seulement le ${longDate(dateOf(o.date)).toLowerCase()}', 'Les autres jours, il reste'),
          option(c, 'bloc', Icons.delete_outline_rounded, 'Ce $what, tous ses jours',
              '${cap(daysSay(b.days))} · ${weekSay(b.week)} · ${hm(b.start)}${b.fixed ? ' – ${hm(b.end)}' : ''}',
              color: red),
          if (same.length > 1)
            option(c, 'tous', Icons.delete_sweep_rounded, 'Les ${same.length} blocs « ${b.label} »',
                'Toutes les semaines, tous les horaires, d\'un coup',
                color: red),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String said;
    VoidCallback undo;
    if (choice == 'jour') {
      store.skipDay(o!);
      said = '« ${b.label} » retiré le ${longDate(dateOf(o.date)).toLowerCase()}';
      undo = () => store.unskipDay(o);
    } else {
      final gone = choice == 'tous' ? same : [b];
      store.removeBlocks(gone.map((x) => x.id));
      said = gone.length > 1 ? '${gone.length} blocs « ${b.label} » supprimés' : '« ${b.label} » supprimé';
      undo = () => store.restoreBlocks(gone);
    }
    if (!mounted) return;
    Navigator.pop(context);
    sayUndo(messenger, said, undo);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final (icon, color) = blockLook(b.label);
    final o = widget.occ;
    final waiting = o != null && store.schedule.statusOf(o) == 'attente';
    Widget time(IconData i, int m, VoidCallback onTap) => Expanded(
          child: OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(i, size: 19, color: color),
              label: Text(hm(m), style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
              style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                  side: BorderSide(color: p.line, width: 1.5))),
        );
    Widget weekPick(String w, String label, IconData? i) =>
        Pick(label, week == w, () => setState(() => week = w),
            color: w == '*' ? null : weekColor(w), icon: i);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Icon(icon, color: color, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Text(b.fixed ? 'Bloc fixe' : 'Repère',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        ),
        BoutonEchanger(ligne, dateOf(widget.occ?.date ?? ymd(DateTime.now()))),
        IconButton(
            tooltip: 'Supprimer',
            onPressed: remove,
            icon: Icon(Icons.delete_outline_rounded, color: prioColors[0])),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: name,
        minLines: 1,
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => save(),
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(hintText: 'Rue, sport, répétition…', hintStyle: TextStyle(color: p.sub)),
      ),
      const SizedBox(height: 14),
      Row(children: [
        time(Icons.schedule_rounded, start, () => pick(true)),
        if (b.fixed) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('→', style: TextStyle(fontSize: 18, color: p.sub)),
          ),
          time(Icons.flag_rounded, end, () => pick(false)),
        ],
      ]),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 1; i <= 7; i++)
          Tooltip(
            message: cap(dayNames[i - 1]),
            child: GestureDetector(
              onTap: () => flip(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: days.contains(i) ? color : Colors.transparent,
                    border: Border.all(color: days.contains(i) ? color : p.line, width: 1.5)),
                child: Text(dayLetters[i - 1],
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: days.contains(i) ? Colors.white : p.sub)),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        weekPick('*', 'Toutes les semaines', null),
        for (final w in ['a', 'b'])
          weekPick(w, store.schedule.nameOf(w),
              isKidsWeek(w) ? Icons.family_restroom_rounded : Icons.self_improvement_rounded),
      ]),
      const SizedBox(height: 18),
      Row(children: [
        if (waiting) ...[
          Expanded(
            child: OutlinedButton(
                onPressed: () {
                  final host = Navigator.of(context).context;
                  Navigator.pop(context);
                  sheet(host, MoveSheet(o, Schedule.mondayOf(dateOf(o.date))));
                },
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                child: const Text('Déplacer ce jour-là',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton(
            onPressed: ok ? save : null,
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: const Text('Enregistrer', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ),
      ]),
    ]);
  }
}
