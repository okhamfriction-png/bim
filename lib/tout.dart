// L'écran Tout : ce qu'il y a à faire aujourd'hui, de haut en bas et en deux secondes.
// 1. l'agenda du jour, 2. les rappels, 3. les tâches, 4. la santé des sept derniers jours.
// Pas de blocs de priorité, pas de fiche : une tâche tient sur une ligne, et un appui la
// déplie en lecture.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'sante.dart';
import 'screens.dart';
import 'store.dart';
import 'types.dart';
import 'ui.dart';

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
          _CutQuestion(),
          _Agenda(),
          _Rappels(),
          _Taches(),
          SanteSept(),
        ],
      );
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

/// 2. LES RAPPELS : ponctuels et ceux qui reviennent. Ajout en un geste, en bas du bloc.
class _Rappels extends StatefulWidget {
  const _Rappels();
  @override
  State<_Rappels> createState() => _RappelsState();
}

class _RappelsState extends State<_Rappels> {
  final ctrl = TextEditingController();
  String repeat = '';
  bool all = false; // déplie les rappels en retard au-delà des quatre premiers
  TimeOfDay time = const TimeOfDay(hour: 9, minute: 0);
  DateTime day = DateTime.now();

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void addIt() {
    final label = ctrl.text.trim();
    if (label.isEmpty) return;
    HapticFeedback.mediumImpact();
    store.saveReminder(null, label, day, time.hour * 60 + time.minute, repeat: repeat);
    ctrl.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = typeColor('rappel');
    final list = store.remindersNow;
    final soon = store.schedule.events
        .where((e) =>
            e['rappel'] == true &&
            e['sante'] == null &&
            e['deleted'] != true &&
            e['done'] != true &&
            '${e['date']}'.compareTo(ymd(DateTime.now())) > 0)
        .toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));

    Widget line(Map<String, dynamic> e, {bool later = false}) {
      final rep = '${e['repeat'] ?? ''}';
      final d = dateOf('${e['date']}');
      final late = !later && ymd(d) != ymd(DateTime.now());
      return InkWell(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          store.removeReminder(e);
          setState(() {});
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 12, 4),
          child: Row(children: [
            IconButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                store.toggleReminder(e);
                setState(() {});
              },
              icon: Icon(Icons.radio_button_unchecked_rounded, color: c, size: 24),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Text('${e['label']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
            ),
            if (rep.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.autorenew_rounded, size: 16, color: p.sub),
              ),
            const SizedBox(width: 7),
            Text(
                later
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

    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      header: PanelHead('Rappels',
          icon: Icons.notifications_active_rounded,
          color: c,
          count: list.isEmpty ? null : '${list.length}'),
      children: [
        for (final e in (all ? list : list.take(4))) line(e),
        if (list.length > 4)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => all = !all),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
              child: Row(children: [
                Icon(all ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20, color: p.sub),
                const SizedBox(width: 8),
                Text(all ? 'Moins' : 'Et ${list.length - 4} de plus',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.sub)),
              ]),
            ),
          ),
        for (final e in soon.take(3)) line(e, later: true),
        // Ajout en un geste : on écrit, on appuie, c'est posé.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: ctrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => addIt(),
                style: TextStyle(fontSize: 15, color: p.ink),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'Ajouter un rappel',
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
              onPressed: addIt,
              icon: Icon(Icons.add_circle_rounded, color: c, size: 28),
              visualDensity: VisualDensity.compact,
            ),
          ]),
        ),
      ],
    );
  }
}

/// 3. LES TÂCHES DU JOUR : une ligne chacune, dépliables en lecture.
class _Taches extends StatefulWidget {
  const _Taches();
  @override
  State<_Taches> createState() => _TachesState();
}

class _TachesState extends State<_Taches> {
  final ctrl = TextEditingController();
  String type = 'video';
  bool later = false;
  bool rhythm = false; // déplie les tâches qui reviennent un autre jour

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void addIt() {
    final title = ctrl.text.trim();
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
    ctrl.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final today = store.todayTasks();
    final rest = store.waiting;
    final back = store.tasks.where((t) => !t.deleted && t.repeats && !today.contains(t)).toList();
    final done = store.doneToday.where((t) => !today.contains(t)).toList();

    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      header: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openLegend(context),
        child: PanelHead('Tâches du jour',
            icon: Icons.task_alt_rounded,
            color: p.accent,
            count: '${today.length}',
            trailing: Icon(Icons.palette_rounded, size: 19, color: p.sub)),
      ),
      children: [
        if (today.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Text(
                'Rien pour aujourd\'hui. Prends-en une dans « Plus tard », ou dis à une tâche quand elle revient.',
                style: TextStyle(fontSize: 14.5, height: 1.4, color: p.sub)),
          ),
        for (final t in today) TaskLine(t, onDone: () => setState(() {})),
        for (final t in done)
          TaskLine(t, onDone: () => setState(() {}), ghost: true),
        // Ajout en un geste, avec le type choisi juste à côté.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 2),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: ctrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => addIt(),
                style: TextStyle(fontSize: 15, color: p.ink),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'Ajouter une tâche',
                  hintStyle: TextStyle(color: p.sub, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            IconButton(
              onPressed: addIt,
              icon: Icon(Icons.add_circle_rounded, color: p.accent, size: 28),
              visualDensity: VisualDensity.compact,
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(children: [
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
        ),
        // Tout le reste est toujours là : rien n'a été perdu avec le backlog.
        if (rest.isNotEmpty)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => later = !later),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: Row(children: [
                Icon(later ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20, color: p.sub),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Plus tard  ·  ${rest.length}',
                      style: TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w800, color: p.sub)),
                ),
              ]),
            ),
          ),
        if (later || today.isEmpty)
          for (final t in rest)
            TaskLine(t, onDone: () => setState(() {}), today: true),
        if (back.isNotEmpty)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => rhythm = !rhythm),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: Row(children: [
                Icon(rhythm ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20, color: p.sub),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Qui reviennent  ·  ${back.length}',
                      style: TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w800, color: p.sub)),
                ),
              ]),
            ),
          ),
        if (rhythm)
          for (final t in back) TaskLine(t, onDone: () => setState(() {})),
      ],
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

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    final k = typeOf(t);
    final c = typeColor(k);
    final done = store.isDone(t);
    final fields = filledFields(t);
    return Column(children: [
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
          child: Row(children: [
            IconButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                store.toggleDone(t);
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
            if (t.repeats)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.autorenew_rounded, size: 16, color: p.sub),
              ),
            if (t.subs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(t.progress,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: p.sub)),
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
          padding: const EdgeInsets.fromLTRB(52, 0, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(typeName(k),
                  style:
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: c)),
              if (t.repeats)
                Text('  ·  revient ${t.repeatLabel}',
                    style: TextStyle(fontSize: 12.5, color: p.sub)),
              if (t.source.isNotEmpty)
                Expanded(
                  child: Text('  ·  ${t.source}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.sub)),
                ),
            ]),
            for (final f in fields) ...[
              const SizedBox(height: 9),
              Text(f.$2.toUpperCase(),
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .6,
                      color: p.sub)),
              const SizedBox(height: 3),
              noteBody(context, fieldOf(t, f.$1), size: 14.5),
            ],
            if (t.note.trim().isNotEmpty || t.links.isNotEmpty || t.whole) ...[
              const SizedBox(height: 8),
              TaskBody(t),
            ],
            // Les sous-tâches restent cochables : c'est elles qui disent ce qui est livré.
            for (final s in t.subs)
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  store.toggleSub(t, s);
                  widget.onDone();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Icon(
                        s.done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 19,
                        color: s.done ? const Color(0xFF22C55E) : p.sub),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s.title,
                          style: TextStyle(
                              fontSize: 14,
                              color: s.done ? p.sub : p.ink,
                              decoration: s.done ? TextDecoration.lineThrough : null)),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
    ]);
  }
}
