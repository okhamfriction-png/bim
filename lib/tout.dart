// L'écran Tout : ce qu'il y a à faire aujourd'hui, de haut en bas et en deux secondes.
// 1. la date et l'agenda du jour, 2. la journée (rappels et tâches dans une seule liste,
// les deux boutons d'ajout en bas), 3. la santé, repliée sur la journée.
// Pas de blocs de priorité, pas de fiche : une tâche tient sur une ligne, et un appui la
// déplie en lecture.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liaison.dart';
import 'models.dart';
import 'sante.dart';
import 'screens.dart';
import 'store.dart';
import 'types.dart';
import 'ui.dart';
import 'url_io.dart' if (dart.library.js_interop) 'url_web.dart';

/// Ce qu'on reconnaît dans le libellé d'un bloc fixe, pour lui donner son icône et sa couleur.
const _looks = <(List<String>, IconData, Color)>[
  (['réveil', 'reveil', 'lever', 'debout'], Icons.alarm_rounded, Color(0xFFF59E0B)),
  (['sport', 'muscu', 'course', 'marche', 'salle'], Icons.fitness_center_rounded,
      Color(0xFF22C55E)),
  (['paris', 'train', 'trajet', 'rer', 'route'], Icons.train_rounded, Color(0xFF0EA5E9)),
  (['repas', 'manger', 'midi', 'dîner', 'diner'], Icons.restaurant_rounded,
      Color(0xFFEC4899)),
  (['coucher', 'dodo', 'nuit', 'sommeil'], Icons.bedtime_rounded, Color(0xFF6366F1)),
  (['naël', 'nael', 'enfants', 'famille', 'école', 'ecole'], Icons.family_restroom_rounded,
      Color(0xFF14B8A6)),
  (['lecture', 'lire'], Icons.menu_book_rounded, Color(0xFF8B5CF6)),
];

(IconData, Color) blockLook(String label) {
  final s = label.toLowerCase();
  for (final l in _looks) {
    for (final w in l.$1) {
      if (s.contains(w)) return (l.$2, l.$3);
    }
  }
  // Tout le reste, ce sont ses créneaux de travail.
  return (Icons.work_rounded, const Color(0xFF3B82F6));
}

/// La légende des couleurs, à un appui de l'en-tête des tâches.
void openLegend(BuildContext context) {
  final p = Pal.of(context);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.card,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Les six types',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 10),
          for (final k in typeOrder)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                TypeDot(k),
                const SizedBox(width: 12),
                Text(typeName(k),
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: p.ink)),
              ]),
            ),
        ]),
      ),
    ),
  );
}

/// La pastille d'un type : l'icône dans un rond de sa couleur, jamais un fond plein.
class TypeDot extends StatelessWidget {
  final String type;
  final double size;
  const TypeDot(this.type, {this.size = 34, super.key});
  @override
  Widget build(BuildContext context) {
    final c = typeColor(type);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c, width: 2),
        color: c.withValues(alpha: .10),
      ),
      child: Icon(typeIcon(type), size: size * .52, color: c),
    );
  }
}

class ToutScreen extends StatelessWidget {
  const ToutScreen({super.key});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.only(top: 2, bottom: 28),
        children: const [
          _NotLinked(),
          _CutQuestion(),
          _Agenda(),
          _Journee(),
          SanteSept(),
        ],
      );
}

/// Tout en haut, dans la barre de l'appli : où en est la semaine, en un chiffre. Une étoile,
/// les points gagnés depuis lundi, rien d'autre.
class WeekPoints extends StatelessWidget {
  final VoidCallback? onTap;
  const WeekPoints({this.onTap, super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        const g = Color(0xFF16A34A);
        return Tooltip(
          message: 'Points gagnés depuis lundi · +${store.valueToday} aujourd\'hui',
          child: Material(
            color: Color.alphaBlend(g.withValues(alpha: .13), p.card),
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 5, 12, 5),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.star_rounded, size: 19, color: g),
                  const SizedBox(width: 5),
                  Text('${store.valueWeek}',
                      style: const TextStyle(
                          fontSize: 18, height: 1.1, fontWeight: FontWeight.w900, color: g)),
                  const SizedBox(width: 5),
                  Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('pts',
                            style: TextStyle(
                                fontSize: 12.5,
                                height: 1.05,
                                fontWeight: FontWeight.w800,
                                color: p.ink)),
                        Text('cette semaine',
                            style: TextStyle(
                                fontSize: 10,
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                color: p.sub)),
                      ]),
                ]),
              ),
            ),
          ),
        );
      });
}

/// Pas relié : rien de ce qui est rangé ailleurs ne peut s'afficher. On le dit en haut, en
/// clair, plutôt que de montrer une appli qui a l'air vide.
class _NotLinked extends StatelessWidget {
  const _NotLinked();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.linked) return const SizedBox.shrink();
        final p = Pal.of(context);
        const c = Color(0xFFF59E0B);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          decoration: BoxDecoration(
            color: Color.alphaBlend(c.withValues(alpha: .12), p.card),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c, width: 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.link_off_rounded, color: c, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Cet appareil n\'est pas relié',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
                'Tes tâches, ton agenda et tes notes sont rangés ailleurs : ils n\'apparaîtront '
                'ici qu\'une fois cet appareil relié. Sur ton téléphone déjà relié : Réglages → '
                'Relier un autre appareil.',
                style: TextStyle(fontSize: 14.5, height: 1.38, color: p.ink)),
            const SizedBox(height: 10),
            Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.icon(
                onPressed: () => sheet(context, const ReceiveLinkSheet()),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Relier avec un code',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              TextButton(
                  onPressed: () => sheet(context, const SyncSheet()),
                  child: const Text('À la main')),
            ]),
          ]),
        );
      });
}

/// Une date ponctuelle attend son heure de fin : on la demande en haut, une seule fois.
class _CutQuestion extends StatelessWidget {
  const _CutQuestion();
  @override
  Widget build(BuildContext context) {
    final e = cutToAsk(DateTime.now());
    return e == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14), child: CutAsk(e));
  }
}

/// 1. L'AGENDA DU JOUR : l'heure, l'icône, le nom. Le créneau en cours ressort.
class _Agenda extends StatelessWidget {
  const _Agenda();
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final now = DateTime.now();
    final m = now.hour * 60 + now.minute;
    final s = store.schedule;
    final occs = s.occs(now)..sort((a, b) => a.start.compareTo(b.start));
    final events = s.eventsOn(now)
      ..sort((a, b) => (a['start'] as num).compareTo(b['start'] as num));
    final lines = <(int, int, String, bool)>[
      for (final o in occs) (o.start, o.end, s.labelOf(o), s.statusOf(o) == 'tenu'),
      for (final e in events)
        ((e['start'] as num).toInt(), (e['start'] as num).toInt(), '${e['label']}', false),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      header: PanelHead(cap(longDate(now)),
          icon: Icons.schedule_rounded, color: p.accent, count: '${lines.length} créneau${lines.length > 1 ? 'x' : ''}'),
      children: [
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Text('Rien de prévu aujourd\'hui.',
                style: TextStyle(fontSize: 14.5, color: p.sub)),
          ),
        for (final l in lines)
          Builder(builder: (context) {
            final cur = l.$1 <= m && m < l.$2;
            final past = l.$2 <= m;
            final (icon, color) = blockLook(l.$3);
            return Container(
              color: cur ? color.withValues(alpha: .13) : null,
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
              child: Row(children: [
                if (cur)
                  Container(
                      width: 4,
                      height: 26,
                      margin: const EdgeInsets.only(right: 9),
                      decoration: BoxDecoration(
                          color: color, borderRadius: BorderRadius.circular(9)))
                else
                  const SizedBox(width: 13),
                Icon(icon, size: 21, color: past && !cur ? p.sub : color),
                const SizedBox(width: 11),
                SizedBox(
                  width: 62,
                  child: Text(hm(l.$1),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: cur ? p.ink : p.sub)),
                ),
                Expanded(
                  child: Text(l.$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: cur ? FontWeight.w900 : FontWeight.w600,
                          color: past && !cur ? p.sub : p.ink)),
                ),
                if (l.$4)
                  Icon(Icons.check_circle_rounded, size: 19, color: const Color(0xFF22C55E)),
              ]),
            );
          }),
      ],
    );
  }
}

/// 2. LA JOURNÉE : les rappels de l'heure et les tâches du jour dans une seule liste.
/// Rien d'autre ne s'y mêle : le reste attend derrière « Plus tard ». En bas, deux
/// boutons pour poser une tâche ou un rappel, chacun avec son icône.
class _Journee extends StatefulWidget {
  const _Journee();
  @override
  State<_Journee> createState() => _JourneeState();
}

class _JourneeState extends State<_Journee> {
  final task = TextEditingController();
  final remind = TextEditingController();
  String type = 'video';
  String repeat = '';
  TimeOfDay time = const TimeOfDay(hour: 9, minute: 0);
  String adding = ''; // '' | 'tache' | 'rappel' : la saisie ouverte en bas
  bool later = false; // déplie tout ce qui attend
  bool rhythm = false; // déplie les tâches qui reviennent un autre jour
  bool soonOpen = false; // déplie les rappels des jours suivants
  bool allLate = false; // déplie les rappels en retard au-delà des quatre premiers
  bool faitOpen = false; // déplie ce qui est déjà coché aujourd'hui

  @override
  void dispose() {
    task.dispose();
    remind.dispose();
    super.dispose();
  }

  void addTask() {
    final title = task.text.trim();
    if (title.isEmpty) return;
    HapticFeedback.mediumImpact();
    const homes = {
      'video': 'Contenu',
      'micro': 'Contenu',
      'maxime': 'Contenu',
      'admin': 'Mission',
      'appel': 'Mission',
      'rappel': 'Personnel',
    };
    store.add(Task(
      title: title,
      domain: homes[type] ?? 'Personnel',
      call: type == 'appel',
      source: 'Bim',
      meta: {'type': type},
    ));
    task.clear();
    setState(() {});
  }

  void addRemind() {
    final label = remind.text.trim();
    if (label.isEmpty) return;
    HapticFeedback.mediumImpact();
    store.saveReminder(
        null, label, DateTime.now(), time.hour * 60 + time.minute, repeat: repeat);
    remind.clear();
    setState(() {});
  }

  /// Une ligne pliante : le chevron, le libellé, le compte.
  Widget fold(String label, int n, bool open, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(children: [
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 20, color: Pal.of(context).sub),
            const SizedBox(width: 8),
            Expanded(
              child: Text('$label  ·  $n',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: Pal.of(context).sub)),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = typeColor('rappel');
    final now = DateTime.now();
    // Une tâche cochée quitte la liste : il ne reste à l'écran que ce qu'il y a à faire.
    // Elle attend derrière « Fait aujourd'hui », d'où on peut la décocher.
    final day = store.todayTasks();
    final today = store.todayLeft;
    final done = store.todayChecked;
    final rest = store.waiting;
    final back =
        store.tasks.where((t) => !t.deleted && t.repeats && !day.contains(t)).toList();
    final list = store.remindersNow;
    final soon = store.schedule.events
        .where((e) =>
            e['rappel'] == true &&
            e['sante'] == null &&
            e['deleted'] != true &&
            e['done'] != true &&
            '${e['date']}'.compareTo(ymd(now)) > 0)
        .toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));

    // Un rappel sur une ligne : même forme qu'une tâche, mais avec son heure.
    Widget line(Map<String, dynamic> e, {bool soon = false}) {
      final rep = '${e['repeat'] ?? ''}';
      final d = dateOf('${e['date']}');
      final late = !soon && ymd(d) != ymd(now);
      return InkWell(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          store.removeReminder(e);
          setState(() {});
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
          child: Row(children: [
            IconButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                store.toggleReminder(e);
                setState(() {});
              },
              icon: Icon(Icons.radio_button_unchecked_rounded, color: c, size: 25),
              visualDensity: VisualDensity.compact,
            ),
            const TypeDot('rappel', size: 30),
            const SizedBox(width: 11),
            Expanded(
              child: Text('${e['label']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
            ),
            if (rep.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.autorenew_rounded, size: 16, color: p.sub),
              ),
            const SizedBox(width: 7),
            Text(
                soon
                    ? '${d.day} ${monthNames[d.month - 1].substring(0, 4)}.'
                    : (late ? 'en retard' : hm((e['start'] as num).toInt())),
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: late ? prioColors[0] : p.sub)),
          ]),
        ),
      );
    }

    // Le bouton d'un ajout : son icône, son nom, sa couleur. Il déplie la saisie dessous.
    Widget addButton(String key, String label, IconData icon, Color color) {
      final on = adding == key;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => adding = on ? '' : key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: on ? color.withValues(alpha: .14) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: on ? color : p.line, width: 1.5),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(on ? Icons.close_rounded : icon, size: 20, color: color),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800, color: p.ink)),
            ]),
          ),
        ),
      );
    }

    final count = list.length + today.length;
    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      header: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openLegend(context),
        child: PanelHead('À faire aujourd\'hui',
            icon: Icons.task_alt_rounded,
            color: p.accent,
            count: '$count',
            trailing: Icon(Icons.palette_rounded, size: 19, color: p.sub)),
      ),
      children: [
        if (count == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Text(
                done.isNotEmpty
                    ? 'Tout est fait pour aujourd\'hui.'
                    : 'Rien pour aujourd\'hui. Prends-en une dans « Plus tard », ou dis à une tâche quand elle revient.',
                style: TextStyle(fontSize: 14.5, height: 1.4, color: p.sub)),
          ),
        // Les rappels d'abord : ils ont une heure, ils passent.
        for (final e in (allLate ? list : list.take(4))) line(e),
        if (list.length > 4)
          fold(allLate ? 'Moins' : 'Rappels en retard', list.length - 4, allLate,
              () => setState(() => allLate = !allLate)),
        for (final t in today)
          TaskLine(t, key: ValueKey(t.id), onDone: () => setState(() {})),
        // Les deux boutons d'ajout, en bas : une tâche ou un rappel.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(children: [
            Row(children: [
              addButton('tache', 'Tâche', Icons.add_task_rounded, p.accent),
              const SizedBox(width: 10),
              addButton('rappel', 'Rappel', Icons.add_alert_rounded, c),
            ]),
            if (adding == 'tache') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: task,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => addTask(),
                    style: TextStyle(fontSize: 15, color: p.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Ce qu\'il y a à faire',
                      hintStyle: TextStyle(color: p.sub, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: addTask,
                  icon: Icon(Icons.add_circle_rounded, color: p.accent, size: 28),
                  visualDensity: VisualDensity.compact,
                ),
              ]),
              Row(children: [
                for (final k in typeOrder)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => type = k),
                      child: Opacity(
                        opacity: type == k ? 1 : .42,
                        child: Column(children: [
                          TypeDot(k, size: type == k ? 32 : 28),
                          const SizedBox(height: 3),
                          Text(typeShort(k),
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: type == k ? typeColor(k) : p.sub)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ],
            if (adding == 'rappel') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: remind,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => addRemind(),
                    style: TextStyle(fontSize: 15, color: p.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Ce dont il faut se souvenir',
                      hintStyle: TextStyle(color: p.sub, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: time);
                    if (t != null) setState(() => time = t);
                  },
                  child: Text(hm(time.hour * 60 + time.minute),
                      style: TextStyle(fontWeight: FontWeight.w800, color: p.sub)),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Quand il revient',
                  initialValue: repeat,
                  onSelected: (v) => setState(() => repeat = v),
                  icon: Icon(Icons.autorenew_rounded,
                      size: 21, color: repeat.isEmpty ? p.sub : c),
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '', child: Text('Une seule fois')),
                    PopupMenuItem(value: 'semaine', child: Text('Toutes les semaines')),
                    PopupMenuItem(value: 'mois', child: Text('Tous les mois')),
                    PopupMenuItem(value: 'an', child: Text('Tous les ans')),
                  ],
                ),
                IconButton(
                  onPressed: addRemind,
                  icon: Icon(Icons.add_circle_rounded, color: c, size: 28),
                  visualDensity: VisualDensity.compact,
                ),
              ]),
            ],
          ]),
        ),
        // Tout le reste est toujours là : rien n'a été perdu avec le backlog.
        if (done.isNotEmpty)
          fold('Fait aujourd\'hui', done.length, faitOpen,
              () => setState(() => faitOpen = !faitOpen)),
        if (faitOpen)
          for (final t in done)
            TaskLine(t, key: ValueKey(t.id), onDone: () => setState(() {}), ghost: true),
        if (soon.isNotEmpty)
          fold('Rappels à venir', soon.length, soonOpen,
              () => setState(() => soonOpen = !soonOpen)),
        if (soonOpen)
          for (final e in soon) line(e, soon: true),
        if (rest.isNotEmpty)
          fold('Plus tard', rest.length, later, () => setState(() => later = !later)),
        if (later || (count == 0 && done.isEmpty))
          for (final t in rest)
            TaskLine(t, key: ValueKey(t.id), onDone: () => setState(() {}), today: true),
        if (back.isNotEmpty)
          fold('Qui reviennent', back.length, rhythm,
              () => setState(() => rhythm = !rhythm)),
        if (rhythm)
          for (final t in back)
            TaskLine(t, key: ValueKey(t.id), onDone: () => setState(() {})),
      ],
    );
  }
}

/// Cocher une tâche qui compte : on ne dit pas « fait », on dit combien. Le nombre et ce
/// qu'on en retient sont gardés jour par jour, et c'est eux que lisent les KPI.
class CountSheet extends StatefulWidget {
  final Task task;
  final DateTime day;
  const CountSheet(this.task, this.day, {super.key});
  @override
  State<CountSheet> createState() => _CountSheetState();
}

class _CountSheetState extends State<CountSheet> {
  // Une tâche qui compte ses sous-tâches ne demande pas de nombre : il se lit sur ses cases.
  late final bool bySubs = widget.task.countsSubs;
  late int n =
      bySubs ? widget.task.subsDoneOn(widget.day) : widget.task.countOn(widget.day);
  late final note = TextEditingController(text: widget.task.noteOn(widget.day));

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void done() {
    if (bySubs) {
      store.setDayNote(widget.task, note.text, day: widget.day);
    } else {
      store.setCount(widget.task, n, day: widget.day, note: note.text);
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    final c = typeColor(typeOf(t));
    final goal = t.countGoal;
    Widget step(int d, IconData icon) => IconButton(
          onPressed: () => setState(() => n = (n + d).clamp(0, 999)),
          icon: Icon(icon, size: 30, color: c),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t.title,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
      const SizedBox(height: 2),
      Text(
          bySubs
              ? '$n ${t.countUnit} sur $goal aujourd\'hui. Le compte suit les cases cochées dans la tâche.'
              : (goal > 0
                  ? 'Combien de ${t.countUnit} ? (objectif : $goal)'
                  : 'Combien de ${t.countUnit} ?'),
          style: TextStyle(fontSize: 14, color: p.sub)),
      const SizedBox(height: 16),
      if (!bySubs) ...[
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          step(-1, Icons.remove_circle_outline_rounded),
          SizedBox(
            width: 118,
            child: Text('$n',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 46,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: n == 0 ? p.sub : c)),
          ),
          step(1, Icons.add_circle_outline_rounded),
        ]),
        const SizedBox(height: 14),
        // Les raccourcis qui évitent de taper trente fois sur le plus.
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in {0, 1, 5, 10, if (goal > 0) goal, 20, 50}.toList()..sort())
            Pick('$v', n == v, () => setState(() => n = v), color: c),
        ]),
        const SizedBox(height: 16),
      ],
      Text('CE QUI S\'EST PASSÉ',
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .6, color: p.sub)),
      TextField(
        controller: note,
        maxLines: 3,
        minLines: 1,
        style: TextStyle(fontSize: 15, color: p.ink),
        decoration: InputDecoration(
          hintText: 'Ce qui a marché, ce qui a raté (facultatif)',
          hintStyle: TextStyle(color: p.sub),
        ),
      ),
      const SizedBox(height: 18),
      Row(children: [
        if (!bySubs)
          TextButton(
              onPressed: () {
                store.setCount(widget.task, 0, day: widget.day, note: note.text);
                Navigator.of(context).pop(true);
              },
              child: Text('Rien fait', style: TextStyle(color: p.sub))),
        const Spacer(),
        FilledButton(onPressed: done, child: const Text('Enregistrer')),
      ]),
      const SizedBox(height: 6),
    ]);
  }
}

/// Coche une tâche : d'un geste si elle dit juste oui ou non, par la fenêtre du compte si
/// elle demande un nombre (même déjà cochée : c'est là qu'on corrige le nombre, ou qu'on
/// dit « rien fait »). Celle qui compte ses sous-tâches les coche toutes d'un coup.
Future<void> tickTask(BuildContext context, Task t, {DateTime? day}) async {
  final d = day ?? DateTime.now();
  if (t.countsSubs) {
    store.tickAllSubs(t);
    return;
  }
  if (t.counts) {
    await sheet<bool>(context, CountSheet(t, d));
    return;
  }
  store.toggleDone(t, d);
}

/// Les sept jours de la semaine d'une tâche qui revient : tenu, raté, ou pas attendu.
/// On voit tout de suite ce qui est passé à la trappe.
class WeekDots extends StatelessWidget {
  final Task task;
  const WeekDots(this.task, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final mon = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final (due, held, counted, _) = store.record(task, mon, today.add(const Duration(days: 1)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (context) {
            final d = DateTime(mon.year, mon.month, mon.day + i);
            final ahead = !d.isBefore(today); // aujourd'hui compris : la journée n'est pas finie
            final born = task.repeatFrom;
            final before = d.isBefore(DateTime(born.year, born.month, born.day));
            final wanted = !before && task.dueOn(d, kids: store.kidsOn(d));
            final ok = task.doneDay(d);
            final missed = wanted && !ok && !ahead;
            final c = ok
                ? const Color(0xFF22C55E)
                : (missed ? prioColors[0] : (wanted ? p.sub : p.line));
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ok || missed ? c.withValues(alpha: .16) : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                        color: d == today && !ok ? p.ink : c,
                        width: d == today || wanted ? 1.6 : 1),
                  ),
                  child: ok
                      ? Icon(Icons.check_rounded, size: 18, color: c)
                      : missed
                          ? Icon(Icons.close_rounded, size: 18, color: c)
                          : wanted
                              ? Container(
                                  width: 5,
                                  height: 5,
                                  decoration:
                                      BoxDecoration(color: c, shape: BoxShape.circle))
                              : null,
                ),
                const SizedBox(height: 3),
                Text(dayLetters[i],
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: d == today ? p.ink : p.sub)),
              ]),
            );
          }),
      ]),
      const SizedBox(height: 6),
      Text(
          due == 0
              ? 'Rien d\'attendu cette semaine.'
              : 'Tenue $held jour${held > 1 ? 's' : ''} sur $due cette semaine'
                  '${task.counts && counted > 0 ? '  ·  $counted ${task.countUnit}' : ''}',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink)),
    ]);
  }
}

/// L'échéance d'une tâche qui court, lue sur sa ligne : rouge le dernier jour ou après,
/// ambre dans la semaine, grise au-delà.
class DeadlineChip extends StatelessWidget {
  final Task task;
  const DeadlineChip(this.task, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final left = task.daysLeft(DateTime.now());
    final c = left <= 1
        ? prioColors[0]
        : (left <= 7 ? const Color(0xFFF59E0B) : p.sub);
    final says = left < 0
        ? 'dépassée de ${-left} j'
        : (left == 0 ? 'aujourd\'hui' : (left == 1 ? 'demain' : 'J-$left'));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c, width: 1.2),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(left <= 1 ? Icons.priority_high_rounded : Icons.event_rounded, size: 13, color: c),
        const SizedBox(width: 4),
        Text('${task.deadlineLabel.replaceFirst('avant le ', '')} · $says',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: c)),
      ]),
    );
  }
}

/// Une tâche sur une ligne : case, pastille de type, titre. Un appui la déplie en lecture.
class TaskLine extends StatefulWidget {
  final Task task;
  final VoidCallback onDone;
  final bool ghost;
  /// Vrai dans « Plus tard » : un bouton met la tâche dans la journée.
  final bool today;
  const TaskLine(this.task,
      {required this.onDone, this.ghost = false, this.today = false, super.key});
  @override
  State<TaskLine> createState() => _TaskLineState();
}

class _TaskLineState extends State<TaskLine> {
  bool open = false;
  final Set<String> openSubs = {}; // les sous-tâches dont le texte est déplié

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    final k = typeOf(t);
    final c = typeColor(k);
    final done = store.isDone(t);
    final fields = filledFields(t);
    final own = Texts.ofTask(t);
    // Ce qui s'écrit à la main : les textes de la tâche (le micro-trottoir, la maxime, la
    // vidéo seule, l'appel), ou ceux de chacune de ses vidéos.
    final scripted = hasScript(k);
    final ownWrite =
        (scripted && (t.subs.isEmpty || k != 'video' || own.any)) || typeFields.containsKey(k);
    Future<void> write([Sub? s]) async {
      await sheet<bool>(context, TextsSheet(t, sub: s));
      if (!mounted) return;
      setState(() {
        if (s != null && Texts.ofSub(s, k).any) openSubs.add(s.title);
      });
      widget.onDone();
    }

    return Column(children: [
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
          child: Row(children: [
            IconButton(
              onPressed: () async {
                HapticFeedback.mediumImpact();
                await tickTask(context, t);
                if (mounted) setState(() {});
                widget.onDone();
              },
              icon: Icon(
                  done
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: done ? const Color(0xFF22C55E) : c,
                  size: 25),
              visualDensity: VisualDensity.compact,
            ),
            TypeDot(k, size: 30),
            const SizedBox(width: 11),
            Expanded(
              child: Text(t.title,
                  maxLines: open ? 3 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done || widget.ghost ? p.sub : p.ink)),
            ),
            if (t.runs) Padding(padding: const EdgeInsets.only(left: 6), child: DeadlineChip(t)),
            // Un seul compteur. Avec des sous-tâches, c'est le leur : cases cochées sur
            // cases à cocher, jamais un objectif écrit ailleurs.
            if (t.subs.isNotEmpty || t.counts)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                    t.subs.isNotEmpty
                        ? t.progress
                        : (t.countGoal > 0
                            ? '${t.countOn(DateTime.now())}/${t.countGoal}'
                            : '${t.countOn(DateTime.now())}'),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: done ? const Color(0xFF16A34A) : p.sub)),
              ),
            if (t.repeats)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.autorenew_rounded, size: 16, color: p.sub),
              ),
            if (t.call)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.priority_high_rounded, size: 18, color: prioColors[0]),
              ),
            if (widget.today)
              IconButton(
                tooltip: 'À faire aujourd\'hui',
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  store.toggleToday(t);
                  widget.onDone();
                },
                icon: Icon(Icons.today_rounded, size: 20, color: p.sub),
                visualDensity: VisualDensity.compact,
              ),
          ]),
        ),
      ),
      // Déplié : ce qu'il y a à savoir, et rien d'autre.
      if (open)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              InfoChip(typeIcon(k), typeName(k), c, tint: true),
              if (t.repeats) InfoChip(Icons.autorenew_rounded, t.repeatLabel, p.sub),
              if (t.source.isNotEmpty)
                InfoChip(Icons.chat_bubble_outline_rounded, t.source, p.sub),
            ]),
            // Ce que la tâche porte elle-même : le script du jour, son hook, sa description.
            if (own.any) ...[const SizedBox(height: 2), TextCards(own, c)],
            for (final f in fields) ...[
              const SizedBox(height: 9),
              Text(f.$2.toUpperCase(),
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .6,
                      color: p.sub)),
              const SizedBox(height: 3),
              noteBody(context, fieldOf(t, f.$1), size: 14.5),
            ],
            if (t.subs.isNotEmpty) const SizedBox(height: 8),
            // Les sous-tâches restent cochables : c'est elles qui disent ce qui est livré.
            // Celle qui porte des textes (une vidéo : son script, son hook, sa description)
            // montre son idée sous son nom, et se déplie pour tout lire et tout copier.
            for (final s in t.subs)
              Builder(builder: (context) {
                final x = Texts.ofSub(s, k);
                final ticked = t.subDone(s); // la case du jour, si la tâche revient
                final shown = openSubs.contains(s.title);
                void fold() => setState(
                    () => shown ? openSubs.remove(s.title) : openSubs.add(s.title));
                void tick() {
                  HapticFeedback.selectionClick();
                  store.toggleSub(t, s);
                  widget.onDone();
                }

                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      InkWell(
                        onTap: tick,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                              ticked
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 22,
                              color: ticked ? const Color(0xFF22C55E) : c),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: x.any ? fold : tick,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.title,
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: ticked ? p.sub : p.ink,
                                          decoration: ticked
                                              ? TextDecoration.lineThrough
                                              : null)),
                                  if (!shown && x.hook.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Text(x.hook,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 13, color: p.sub)),
                                    ),
                                ]),
                          ),
                        ),
                      ),
                      if (scripted && (k == 'video' || x.any))
                        IconButton(
                          onPressed: () => write(s),
                          icon: Icon(Icons.edit_rounded, size: 17, color: p.sub),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 30),
                          tooltip: 'Écrire son script, son hook, sa description',
                        ),
                      if (x.any)
                        IconButton(
                          onPressed: fold,
                          icon: Icon(
                              shown
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 24,
                              color: p.ink),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: shown ? 'Replier' : 'Ouvrir',
                        ),
                    ]),
                  ),
                  if (x.any && shown)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextCards(x, c),
                    ),
                ]);
              }),
            if (t.note.trim().isNotEmpty || t.links.isNotEmpty || t.whole) ...[
              const SizedBox(height: 8),
              TaskBody(t),
            ],
            if (t.repeats || t.counts) ...[
              const SizedBox(height: 14),
              Row(children: [
                Icon(Icons.date_range_rounded, size: 16, color: p.sub),
                const SizedBox(width: 6),
                Text('Cette semaine',
                    style: TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800, color: p.ink)),
              ]),
            ],
            // Une tâche qui revient est éphémère : le jour passé ne se rattrape pas, alors
            // la semaine se lit d'un coup d'œil, tenue ou ratée.
            if (t.repeats) ...[
              const SizedBox(height: 10),
              WeekDots(t),
            ],
            if (t.counts) ...[
              const SizedBox(height: 9),
              InkWell(
                onTap: () async {
                  await sheet<bool>(context, CountSheet(t, DateTime.now()));
                  if (mounted) setState(() {});
                  widget.onDone();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Icon(Icons.tag_rounded, size: 17, color: c),
                    const SizedBox(width: 7),
                    Text(
                        '${t.countsSubs ? t.subsDone : t.countOn(DateTime.now())} ${t.countUnit}'
                        '${t.countGoal > 0 ? ' sur ${t.countGoal}' : ''} aujourd\'hui',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800, color: p.ink)),
                    const SizedBox(width: 8),
                    Text(t.countsSubs ? 'Noter' : 'Modifier',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: c,
                            decoration: TextDecoration.underline)),
                  ]),
                ),
              ),
              if (t.noteOn(DateTime.now()).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(t.noteOn(DateTime.now()),
                      style: TextStyle(fontSize: 14, height: 1.35, color: p.ink)),
                ),
            ],
            // Tout se remplit à la main : les textes d'un côté, le reste de la tâche de l'autre.
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (ownWrite)
                _Act(
                    Icons.edit_note_rounded,
                    own.any || fields.isNotEmpty
                        ? 'Modifier les textes'
                        : (scripted ? 'Écrire le script' : 'Remplir la fiche'),
                    c,
                    () => write()),
              _Act(Icons.tune_rounded, 'Modifier la tâche', p.sub, () async {
                await sheet(context, TaskSheet(task: t));
                if (mounted) setState(() {});
                widget.onDone();
              }),
            ]),
          ]),
        ),
    ]);
  }
}

/// Un petit bouton en pastille, sous une tâche dépliée.
class _Act extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Act(this.icon, this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Material(
      color: color.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.ink)),
          ]),
        ),
      ),
    );
  }
}

/// Écrire à la main ce qui se dit et ce qui se colle : les temps du script, le hook, la
/// description, et les champs du type (qui appeler, pourquoi). Pour une tâche — le
/// micro-trottoir du jour, la maxime — ou pour une de ses sous-tâches, une vidéo parmi trois.
class TextsSheet extends StatefulWidget {
  final Task task;
  final Sub? sub;
  const TextsSheet(this.task, {this.sub, super.key});
  @override
  State<TextsSheet> createState() => _TextsSheetState();
}

class _TextsSheetState extends State<TextsSheet> {
  late final String type = typeOf(widget.task);
  late final bool scripted = hasScript(type);
  late final Texts x =
      widget.sub == null ? Texts.ofTask(widget.task) : Texts.ofSub(widget.sub!, type);

  /// Les champs du type (l'appel : qui, pourquoi), que seule la tâche porte.
  late final List<(String, String, bool)> plain =
      widget.sub == null ? (typeFields[type] ?? const []) : const [];
  late final Map<String, TextEditingController> fields = {
    if (scripted) ...{
      for (final s in schemeOf(type))
        s.$1: TextEditingController(
            text: [for (final part in x.script) if (part.$1 == s.$1) part.$3].join('\n')),
      'hook': TextEditingController(text: x.hook),
      'description': TextEditingController(text: x.description),
    },
    for (final f in plain) f.$1: TextEditingController(text: fieldOf(widget.task, f.$1)),
  };

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    store.setTexts(widget.task, widget.sub, {for (final e in fields.entries) e.key: e.value.text},
        script: scripted);
    Navigator.of(context).pop(true);
  }

  Widget field(String key, String label, IconData icon, Color color, {int lines = 1}) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label.toUpperCase(),
              style: TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: .6, color: p.sub)),
        ]),
        TextField(
          controller: fields[key],
          minLines: lines,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          keyboardType: TextInputType.multiline,
          style: TextStyle(fontSize: 15.5, height: 1.4, color: p.ink),
          decoration: InputDecoration(
              hintText: fieldHints[key], isDense: true, hintStyle: TextStyle(color: p.sub)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = typeColor(type);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            TypeDot(type, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(widget.sub?.title ?? widget.task.title,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
            ),
          ]),
          if (widget.sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(widget.task.title, style: TextStyle(fontSize: 13.5, color: p.sub)),
            ),
          if (scripted) ...[
            for (final s in schemeOf(type)) field(s.$1, s.$2, s.$3, s.$4, lines: 2),
            field('hook', 'Hook', Icons.title_rounded, c),
            field('description', 'Description', Icons.edit_note_rounded, c, lines: 3),
          ],
          for (final f in plain)
            field(f.$1, f.$2, Icons.short_text_rounded, c, lines: f.$3 ? 2 : 1),
          const SizedBox(height: 20),
          Row(children: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('Annuler', style: TextStyle(color: p.sub))),
            const Spacer(),
            FilledButton(
                onPressed: save,
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15)),
                child: const Text('Enregistrer',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          ]),
          const SizedBox(height: 6),
        ]);
  }
}


/// Une pastille d'information : une icône et quelques mots. Teintée pour le type de la
/// tâche, simplement cerclée pour le reste.
class InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool tint;
  const InfoChip(this.icon, this.text, this.color, {this.tint = false, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tint ? color.withValues(alpha: .14) : null,
        borderRadius: BorderRadius.circular(99),
        border: tint ? null : Border.all(color: p.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: tint ? p.ink : p.sub)),
        ),
      ]),
    );
  }
}

/// Une carte à copier d'un geste : son icône et son nom, le bouton Copier en face, le
/// contenu bien lisible dessous. Une carte par chose à coller.
class CopyCard extends StatefulWidget {
  final IconData icon;
  final String label, copy;
  final Color color;
  final Widget child;
  const CopyCard(this.icon, this.label, this.copy, this.color,
      {required this.child, super.key});
  @override
  State<CopyCard> createState() => _CopyCardState();
}

class _CopyCardState extends State<CopyCard> {
  bool copied = false, refused = false;

  /// « Copié » ne s'affiche que si le texte est vraiment parti : un navigateur peut refuser.
  Future<void> copy() async {
    var ok = true;
    try {
      await Clipboard.setData(ClipboardData(text: widget.copy));
    } catch (_) {
      ok = copyFallback(widget.copy);
    }
    if (!mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      copied = ok;
      refused = !ok;
    });
    Future.delayed(Duration(milliseconds: ok ? 1600 : 2600), () {
      if (mounted) setState(() => copied = refused = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = widget.color;
    const ok = Color(0xFF16A34A);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 13),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .04),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
                color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(9)),
            child: Icon(widget.icon, size: 17, color: c),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(widget.label,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
          ),
          Material(
            color: copied
                ? ok
                : refused
                    ? const Color(0xFFDC2626)
                    : c.withValues(alpha: .13),
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: copy,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      copied
                          ? Icons.check_rounded
                          : refused
                              ? Icons.close_rounded
                              : Icons.copy_rounded,
                      size: 15,
                      color: copied || refused ? Colors.white : c),
                  const SizedBox(width: 6),
                  Text(copied ? 'Copié' : (refused ? 'Refusée' : 'Copier'),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: copied || refused ? Colors.white : p.ink)),
                ]),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 11),
        Padding(padding: const EdgeInsets.only(right: 2), child: widget.child),
      ]),
    );
  }
}

/// Les cartes d'un jeu de textes, toujours dans le même ordre : Script, Hook, Description.
/// Les mêmes pour une vidéo, un micro-trottoir ou une maxime : on reconnaît la forme.
class TextCards extends StatelessWidget {
  final Texts x;
  final Color color;
  const TextCards(this.x, this.color, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final plain = TextStyle(fontSize: 15, height: 1.45, color: p.ink);
    return Column(children: [
      if (x.script.isNotEmpty)
        CopyCard(Icons.mic_rounded, 'Script', x.scriptText, color, child: ScriptView(x.script)),
      if (x.hook.isNotEmpty)
        CopyCard(Icons.title_rounded, 'Hook', x.hook, color,
            child: SelectableText(x.hook,
                style: TextStyle(
                    fontSize: 17, height: 1.3, fontWeight: FontWeight.w800, color: p.ink))),
      if (x.description.isNotEmpty)
        CopyCard(Icons.edit_note_rounded, 'Description', x.description, color,
            child: SelectableText(x.description, style: plain)),
      for (final (label, text) in x.extras)
        CopyCard(Icons.sticky_note_2_outlined, label, text, color,
            child: SelectableText(text, style: plain)),
    ]);
  }
}

/// Les temps d'un script, chacun avec son repère (l'éclair de l'accroche, le point
/// d'interrogation de la question, le drapeau de la fin). Un filet de couleur les tient à gauche.
class ScriptView extends StatelessWidget {
  final List<(String, String, String)> parts; // (clé, libellé, texte)
  const ScriptView(this.parts, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, (k, label, text)) in parts.indexed)
        Container(
          width: double.infinity,
          margin: EdgeInsets.only(top: i == 0 ? 0 : 14),
          padding: const EdgeInsets.only(left: 11),
          decoration: BoxDecoration(
            border: Border(
                left: BorderSide(color: scriptLook(k).$2.withValues(alpha: .7), width: 3)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(scriptLook(k).$1, size: 15, color: scriptLook(k).$2),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w900, color: scriptLook(k).$2)),
            ]),
            // Une phrase par ligne, avec un peu d'air entre deux : ça se lit en tournant.
            for (final line in text.split('\n').where((l) => l.trim().isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: SelectableText(line.trim(),
                    style: TextStyle(fontSize: 15.5, height: 1.42, color: p.ink)),
              ),
          ]),
        ),
    ]);
  }
}
