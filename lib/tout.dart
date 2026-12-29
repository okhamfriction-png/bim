import 'fiche.dart';
// L'ordre du jour : ce qu'il y a à faire aujourd'hui, de haut en bas et en deux secondes.
// 1. la date et l'agenda du jour, 2. Today puis To do, deux boîtes qui se referment, 3. la
// santé, repliée sur la journée. On ajoute par le « + » en haut à droite de chaque bloc.
// Pas de blocs de priorité, pas de fiche : une tâche tient sur une ligne, et un appui la
// déplie en lecture.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ajout.dart';
import 'avenir.dart';
import 'blocs.dart';
import 'evenement.dart';
import 'google.dart';
import 'jours.dart';
import 'idees.dart';
import 'liaison.dart';
import 'models.dart';
import 'rappels.dart';
import 'rangs.dart';
import 'sante.dart';
import 'screens.dart';
import 'store.dart';
import 'themes.dart';
import 'icones.dart';
import 'types.dart';
import 'ui.dart';
import 'video.dart';
import 'url_io.dart' if (dart.library.js_interop) 'url_web.dart';

/// Les icônes, à un appui de l'en-tête des tâches : ce que chacune veut dire.
void openLegend(BuildContext context) => sheet<void>(context, const IconGrid());

/// Toutes les icônes avec leur nom. Avec [onPick], on en choisit une ; vide, elle redevient
/// automatique.
class IconGrid extends StatelessWidget {
  final String current;
  final void Function(String)? onPick;
  const IconGrid({this.current = '', this.onPick, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget cell(String k, String name, Widget pic) => Semantics(
          button: onPick != null,
          selected: onPick != null && current == k,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onPick == null ? null : () => onPick!(k),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: onPick != null && current == k ? p.accent.withValues(alpha: .22) : null),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                pic,
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(name,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.ink)),
                ),
              ]),
            ),
          ),
        );
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth / (box.maxWidth / 82).floor()).floorToDouble();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(onPick == null ? 'Les icônes' : 'Choisir l\'icône',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
        const SizedBox(height: 8),
        Wrap(children: [
          if (onPick != null)
            SizedBox(width: w, child: cell('', 'Automatique', Icon(Icons.auto_awesome_rounded, size: 34, color: p.sub))),
          for (final e in looks.entries)
            SizedBox(width: w, child: cell(e.key, e.value.$1, TypeDot(e.key))),
        ]),
      ]);
    });
  }
}

/// Ce qui est fait quitte la liste : on le dit, et on peut revenir dessus aussitôt.
void saidDone(ScaffoldMessengerState says, Task t, VoidCallback undo) =>
    sayUndo(says, 'Fait : ${t.title}', undo);

/// L'historique, à un appui de l'en-tête des tâches : ce qui a été fait, et ce qui ne l'a pas été.
Future<void> openHistory(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pal.of(context).card,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => const HistorySheet(),
    );

/// Une journée passée, la veille à l'ouverture : d'abord ce qui est resté sans coche, puis ce
/// qui a été fait, avec son compte. Les flèches passent d'un jour à l'autre, les pastilles
/// élargissent à la semaine, au mois, à tout. Un appui sur une ligne montre ce qu'elle portait
/// ce jour-là (les vidéos, la maxime) ; un appui sur la coche la coche ou revient dessus. Le
/// « + » sous la journée note ce qui a été fait sans être coché à temps.
class HistorySheet extends StatefulWidget {
  const HistorySheet({super.key});
  @override
  State<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<HistorySheet> {
  static const g = Color(0xFF16A34A);

  /// Les périodes : nombre de jours, aujourd'hui compris. 0 : tout.
  static const spans = {7: '7 jours', 30: '30 jours', 0: 'Tout'};
  int? span; // null : un seul jour, `day`
  late DateTime day = yesterday;
  final Set<String> open = {}; // les lignes dépliées
  final Set<String> openSubs = {}; // et leurs vidéos

  DateTime get today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime get yesterday => DateTime(today.year, today.month, today.day - 1);

  void step(int n) => setState(() => day = DateTime(day.year, day.month, day.day + n));

  /// La coche : faite, on revient dessus ; restée sans coche, on la rattrape ce jour-là.
  Future<void> tick(Done e) async {
    HapticFeedback.selectionClick();
    final t = e.task;
    if (t.counts) {
      await sheet<bool>(context, CountSheet(t, dateOf(e.day)));
    } else if (t.repeats) {
      store.toggleDone(t, dateOf(e.day));
    } else {
      store.reopen(t);
    }
    if (mounted) setState(() {});
  }

  /// Le « + » sous une journée : une tâche faite ce jour-là, notée après coup.
  Widget addPast(Pal p) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Center(
          child: IconButton(
            tooltip: 'Ajouter ce qui a été fait ce jour-là',
            onPressed: () async {
              HapticFeedback.selectionClick();
              await sheet(context, AddTaskSheet(doneOn: day));
              if (mounted) setState(() {});
            },
            style: IconButton.styleFrom(
                fixedSize: const Size(44, 44),
                side: BorderSide(color: p.accent, width: 2),
                foregroundColor: p.accent),
            icon: const Icon(Icons.add_rounded, size: 24),
          ),
        ),
      );

  String say(DateTime d) => d == today
      ? 'Aujourd\'hui'
      : (d == yesterday ? 'Hier · ${longDate(d).toLowerCase()}' : longDate(d));

  Widget points(int pts, {double size = 13}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$pts', style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: g)),
        const SizedBox(width: 3),
        Icon(Icons.sports_basketball_rounded, size: size + 1, color: const Color(0xFFF97316)),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final from = span == null
        ? day
        : (span == 0 ? null : DateTime(today.year, today.month, today.day - span! + 1));
    final all = store.history(from: from, to: span == null ? day : today);
    final days = <String, List<Done>>{};
    for (final e in all) {
      days.putIfAbsent(e.day, () => []).add(e);
    }
    int sum(List<Done> l) => l.fold(0, (a, e) => a + e.points);
    Widget arrow(int n, IconData icon, String tip, bool on) => IconButton(
        onPressed: on ? () => step(n) : null,
        tooltip: tip,
        icon: Icon(icon, size: 26, color: on ? p.ink : p.line),
        visualDensity: VisualDensity.compact);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .86),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Text('Historique',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  Pick('Hier', span == null && day == yesterday, () => setState(() {
                        span = null;
                        day = yesterday;
                      })),
                  for (final e in spans.entries)
                    Pick(e.value, span == e.key, () => setState(() => span = e.key)),
                ]),
              ),
              if (span == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 18, 2),
                  child: Row(children: [
                    arrow(-1, Icons.chevron_left_rounded, 'La veille', true),
                    Expanded(
                      child: Text(say(day),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w900, color: p.ink)),
                    ),
                    arrow(1, Icons.chevron_right_rounded, 'Le lendemain', day.isBefore(today)),
                    const SizedBox(width: 4),
                    points(sum(all), size: 15),
                  ]),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                  child: Row(children: [
                    Expanded(
                      child: Text('Total',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w900, color: p.ink)),
                    ),
                    points(sum(all), size: 15),
                  ]),
                ),
              if (all.isEmpty) ...[
                Padding(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, span == null ? 0 : 26),
                  child: Text(
                      span == null ? 'Rien ce jour-là.' : 'Ce que tu coches arrive ici.',
                      style: TextStyle(fontSize: 14.5, color: p.sub)),
                ),
                if (span == null) addPast(p),
              ] else
                Flexible(
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(8, 2, 12, 18),
                      children: [
                        for (final d in days.keys) ...[
                          if (span != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 14, 6, 4),
                              child: Row(children: [
                                Expanded(
                                  child: Text(say(dateOf(d)),
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                          color: p.sub)),
                                ),
                                points(sum(days[d]!)),
                              ]),
                            ),
                          for (final e in days[d]!) line(p, e),
                        ],
                        if (span == null) addPast(p),
                      ]),
                ),
            ]),
      ),
    );
  }

  /// Une étape validée dans Publier : elle se lit, elle ne se décoche pas d'ici.
  Widget etape(Pal p, Done e) => Row(children: [
        const SizedBox(
            width: 40,
            height: 44,
            child: Icon(Icons.check_circle_rounded, color: Color(0xFF22C55E), size: 24)),
        TypeDot.of(e.task, size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
            Text(e.step, style: TextStyle(fontSize: 12.5, height: 1.3, color: p.sub)),
          ]),
        ),
      ]);

  Widget line(Pal p, Done e) {
    final t = e.task;
    if (e.step.isNotEmpty) return etape(p, e);
    final d = dateOf(e.day);
    final key = '${t.id}|${e.day}';
    final shown = open.contains(key);
    // Les vidéos du jour se lisent « 2/4 » ; le reste dit ce qu'il a compté.
    final vids = t.blankDaily && (t.keptOn(d) || e.day == ymd(today) || !e.kept)
        ? t.subsOn(d)
        : const <Sub>[];
    final n = vids.where((s) => e.day == ymd(today) ? t.subDoneOn(s, d) : s.done).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        IconButton(
          onPressed: () => tick(e),
          tooltip: !e.kept
              ? 'La cocher ce jour-là'
              : (t.counts ? 'Modifier le compte' : 'Remettre à faire'),
          // Vert : faite. Rouge, vide : restée sans coche. Entre les deux : commencée.
          icon: Icon(
              !e.kept
                  ? Icons.radio_button_unchecked_rounded
                  : (e.part ? Icons.timelapse_rounded : Icons.check_circle_rounded),
              color: e.kept ? const Color(0xFF22C55E) : prioColors[0],
              size: 24),
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => shown ? open.remove(key) : open.add(key)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                TypeDot.of(t, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(t.title,
                      maxLines: shown ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
                ),
                if (vids.isNotEmpty || e.count > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(vids.isNotEmpty ? '$n/${vids.length}' : t.countSay(e.count),
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800, color: p.sub)),
                  ),
                const SizedBox(width: 4),
                Icon(
                    shown
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 22,
                    color: p.sub),
              ]),
            ),
          ),
        ),
      ]),
      if (shown)
        Padding(padding: const EdgeInsets.fromLTRB(48, 0, 4, 12), child: detail(p, e, key)),
    ]);
  }

  /// Ce que la tâche portait ce jour-là : ses vidéos, ses textes, ses notes.
  Widget detail(Pal p, Done e, String key) {
    final t = e.task;
    final d = dateOf(e.day);
    final k = typeOf(t);
    final c = taskLook(t).$2;
    final own = t.textsOn(d);
    final subs = t.subsOn(d);
    final now = e.day == ymd(today);
    final note = t.noteOn(d);
    final fields = filledFields(t);
    // La note d'une tâche qui revient est une consigne de tous les jours : pas ici.
    final body = !t.repeats && (t.note.trim().isNotEmpty || t.links.isNotEmpty);
    if (!own.any && subs.isEmpty && note.isEmpty && fields.isEmpty && !body) {
      return Text('Rien d\'écrit.', style: TextStyle(fontSize: 13.5, color: p.sub));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, s) in subs.indexed)
        Builder(builder: (context) {
          final x = Texts.ofSub(s, k);
          final id = '$key|$i';
          final shown = openSubs.contains(id);
          final ticked = now ? t.subDoneOn(s, d) : s.done;
          void fold() =>
              setState(() => shown ? openSubs.remove(id) : openSubs.add(id));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  t.repeats && !now ? store.togglePastSub(t, i, d) : store.toggleSub(t, s);
                  setState(() {});
                },
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                      ticked
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 21,
                      color: ticked ? const Color(0xFF22C55E) : c),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: x.any ? fold : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.title,
                          style: TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
                      if (!shown && (x.hook.isNotEmpty || (k == 'video' && !x.any)))
                        Text(x.hook.isNotEmpty ? x.hook : 'Vide',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: p.sub)),
                    ]),
                  ),
                ),
              ),
              if (x.any)
                IconButton(
                  onPressed: fold,
                  icon: Icon(
                      shown
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: p.ink),
                  visualDensity: VisualDensity.compact,
                  tooltip: shown ? 'Replier' : 'Ouvrir',
                ),
            ]),
            if (x.any && shown) TextCards(x, c),
          ]);
        }),
      if (own.any) TextCards(own, c),
      for (final f in fields) ...[
        const SizedBox(height: 8),
        Text(f.$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: p.sub)),
        noteBody(context, fieldOf(t, f.$1), size: 14.5),
      ],
      if (note.isNotEmpty) ...[const SizedBox(height: 8), noteBody(context, note, size: 14.5)],
      if (body) ...[const SizedBox(height: 8), TaskBody(t)],
    ]);
  }
}

/// La pastille d'un sujet : l'icône dans son carré teinté, comme dans Publier.
class TypeDot extends StatelessWidget {
  final String type;
  final Task? task;
  final double size;
  const TypeDot(this.type, {this.size = 34, super.key}) : task = null;

  /// Celle d'une tâche : ce qu'elle est vraiment, au-delà de son type.
  const TypeDot.of(Task this.task, {this.size = 34, super.key}) : type = '';
  @override
  Widget build(BuildContext context) {
    final k = task == null ? type : lookOf(task!);
    final c = lookColor(k);
    return Semantics(
      label: looks[k]?.$1,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * .28), color: c.withValues(alpha: .16)),
        child: Icon(lookIcon(k), size: size * .62, color: c),
      ),
    );
  }
}

class ToutScreen extends StatelessWidget {
  const ToutScreen({super.key});
  @override
  Widget build(BuildContext context) => ListView(
        // La fin de la liste passe au-dessus des icônes qui flottent.
        padding: const EdgeInsets.only(top: 2, bottom: dockSpace),
        children: const [
          _NotLinked(),
          _CutQuestion(),
          RangsBande(),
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
        // Le nombre, puis le ballon : « 3 ballons ». Pas de mot, le ballon dit ce qu'on compte.
        return Tooltip(
          message: 'Points de la semaine · +${store.valueToday} aujourd\'hui',
          child: Material(
            color: Color.alphaBlend(g.withValues(alpha: .13), p.card),
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 5, 10, 5),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${store.valueWeek}',
                      style: const TextStyle(
                          fontSize: 18, height: 1.1, fontWeight: FontWeight.w900, color: g)),
                  const SizedBox(width: 5),
                  const Icon(Icons.sports_basketball_rounded, size: 20, color: Color(0xFFF97316)),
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
  Widget build(BuildContext context) =>
      ListenableBuilder(
          listenable: Listenable.merge([store, agendas]), builder: (context, _) => _card(context));

  Widget _card(BuildContext context) {
    final p = Pal.of(context);
    final now = DateTime.now();
    final m = now.hour * 60 + now.minute;
    final s = store.schedule;
    final occs = s.occs(now)..sort((a, b) => a.start.compareTo(b.start));
    final events = s.eventsOn(now)
      ..sort((a, b) => (a['start'] as num).compareTo(b['start'] as num));
    // (début, fin, nom, tenu, l'événement Google si c'en est un, le bloc si c'en est un).
    // Une journée entière est en tête.
    final lines = <(int, int, String, bool, Map<String, dynamic>?, Occ?)>[
      for (final o in occs) (o.start, o.end, s.labelOf(o), s.statusOf(o) == 'tenu', null, o),
      for (final e in events)
        ((e['start'] as num).toInt(), (e['start'] as num).toInt(), '${e['label']}', false, null, null),
      for (final e in agendas.on(now))
        (
          e['j'] == true ? -1 : (e['s'] as num).toInt(),
          (e['e'] as num).toInt(),
          eventGenre('${e['t']}').name,
          false,
          e,
          null
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    // Les rappels arrivent ici, le jour dit : ceux d'avant restés ouverts, puis ceux du jour.
    final reminders = store.remindersToday;

    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      header: PanelHead('Agenda du jour',
          icon: Icons.schedule_rounded,
          color: p.accent,
          count: shortDay(now),
          trailing: AddPlus('Nouveau rappel', rappelColor, () => openReminder(context))),
      children: [
        if (lines.isEmpty && reminders.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Text('Rien de prévu aujourd\'hui.',
                style: TextStyle(fontSize: 14.5, color: p.sub)),
          ),
        // Un changement que Google a refusé : dit une fois, il le ferme quand il l'a lu.
        for (final (id, r) in agendas.refusals) RefusalLine(id, r),
        for (final l in lines)
          Builder(builder: (context) {
            final g = l.$5;
            final cur = l.$1 >= 0 && l.$1 <= m && m < l.$2;
            final past = l.$2 <= m;
            final (icon, color) =
                g == null ? blockLook(l.$3) : eventLook('${g['t']}', agendas.colorOf('${g['a']}'));
            final o = l.$6;
            return InkWell(
              onTap: g != null
                  ? () => openGoogle(context, g)
                  : o != null
                      ? () => openBlock(context, o.block, occ: o)
                      : null,
              child: Container(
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
                  child: Text(l.$1 < 0 ? 'Journée' : hm(l.$1),
                      style: TextStyle(
                          fontSize: l.$1 < 0 ? 12.5 : 14,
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
            ));
          }),
        // Un rappel : sa cloche, son heure, et la case à cocher au bout. Appui long : supprimer.
        for (final e in reminders)
          Builder(builder: (context) {
            final done = e['done'] == true;
            final late = '${e['date']}' != ymd(now);
            final (glyph, bell) = reminderLook(e);
            return InkWell(
              onTap: () => openReminder(context, event: e),
              onLongPress: () {
                HapticFeedback.mediumImpact();
                store.removeReminder(e);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(25, 5, 4, 5),
                child: Row(children: [
                  Icon(glyph, size: 21, color: done ? p.sub : bell),
                  const SizedBox(width: 11),
                  SizedBox(
                    width: 62,
                    child: Text(late ? 'En retard' : hm((e['start'] as num).toInt()),
                        style: TextStyle(
                            fontSize: late ? 12.5 : 14,
                            fontWeight: FontWeight.w800,
                            color: late ? prioColors[0] : p.sub)),
                  ),
                  Expanded(
                    child: Text('${e['label']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            decoration: done ? TextDecoration.lineThrough : null,
                            color: done ? p.sub : p.ink)),
                  ),
                  if (!done) CallButton(e),
                  if ('${e['repeat'] ?? ''}'.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                          message: reminderRepeatSay(e),
                          child: Icon(Icons.autorenew_rounded, size: 16, color: p.sub)),
                    ),
                  IconButton(
                    tooltip: done ? 'Rouvrir' : 'Fait',
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      store.toggleReminder(e);
                    },
                    icon: Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: done ? const Color(0xFF22C55E) : bell,
                        size: 25),
                    visualDensity: VisualDensity.compact,
                  ),
                ]),
              ),
            );
          }),
      ],
    );
  }
}

/// 2. LES TÂCHES, en deux boîtes nettes. Today : ce qu'il y a à faire aujourd'hui. To do : ce
/// qu'il y a à faire à terme, dans les priorités cochées par son filtre. Chacune se referme d'un
/// appui sur son en-tête, et reste comme il l'a laissée. Les rappels sont dans l'agenda du jour ;
/// on ajoute par le « + » au bout de chaque en-tête (ajout.dart), et tout ce qui est programmé se lit dans le récap
/// (recap.dart).
class _Journee extends StatelessWidget {
  const _Journee();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        // Ce qui reste à faire. Ce qui est coché s'en va : on le retrouve dans l'historique.
        final all = store.todayTasks().where((t) => t.meta['apercuIdees'] != true);
        final today = [for (final t in all) if (!Store.stays(t)) t];
        final visible = store.seenToday(today);
        final later = [for (final t in all) if (Store.stays(t)) t];
        final shown = [for (final t in later) if (store.shownPrios.contains(t.prio)) t];
        return Column(children: [
          _box(
            context,
            key: 'today',
            title: 'Today',
            showPrio: true,
            icon: Icons.wb_sunny_rounded,
            color: p.accent,
            tasks: visible,
            total: today.length,
            filter: _PrioFilter(today, today: true),
            empty: today.isNotEmpty ? 'Aucune tâche avec ces filtres. Choisis Tout pour les revoir.' : store.history(from: DateTime.now()).isEmpty
                ? 'Rien de prévu aujourd\'hui.'
                : 'Tout est fait pour aujourd\'hui.',
            // L'historique : tout ce qui a quitté la liste, jour par jour.
            tool: ('Historique', Icons.history_rounded, () => openHistory(context)),
          ),
          const Avenir(),
          _box(
            context,
            key: 'todo',
            title: 'To do',
            icon: Icons.task_alt_rounded,
            color: const Color(0xFF3B82F6),
            tasks: shown,
            // Plusieurs priorités à la fois : chaque ligne dit la sienne.
            showPrio: true,
            // Rien à montrer, mais des tâches cachées par le filtre : on le dit.
            empty: later.isEmpty
                ? 'Rien en attente.'
                : store.shownPrios.isEmpty
                    ? 'Coche une priorité dans le filtre.'
                    : 'Rien en ${prioList(store.shownPrios)}. '
                        '${later.length} tâche${later.length > 1 ? 's' : ''} en ${prioList({for (final t in later) t.prio})}.',
            filter: _PrioFilter(later),
            tool: ('Les types', Icons.palette_rounded, () => openLegend(context)),
          ),
        ]);
      });

  Widget _box(BuildContext context,
      {required String key,
      required String title,
      required IconData icon,
      required Color color,
      required List<Task> tasks,
      int? total,
      bool showPrio = false,
      required String empty,
      Widget? filter,
      required (String, IconData, VoidCallback) tool}) {
    final p = Pal.of(context);
    final fold = 'plie-$key'; // présent : la boîte est refermée
    final open = !store.openSections.contains(fold);
    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      header: Semantics(
        button: true,
        label: '$title, ${open ? 'refermer' : 'ouvrir'}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            store.toggleSection(fold);
          },
          child: PanelHead(title,
              icon: icon,
              color: color,
              count: total != null && total > tasks.length ? '${tasks.length}/$total' : '${tasks.length}',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (key == 'today')
                  IconButton(
                    tooltip: 'Idées',
                    icon: const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217)),
                    onPressed: () => sheet(context, const Idees()),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  ),
                ?filter,
                IconButton(
                  onPressed: tool.$3,
                  tooltip: tool.$1,
                  icon: Icon(tool.$2, size: 21, color: p.sub),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                ),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 24, color: p.sub),
                // Ce qu'on ajoute ici va ici.
                AddPlus(key == 'today' ? 'Nouvelle tâche du jour' : 'Nouvelle tâche à terme', color,
                    () => sheet<void>(context, AddTaskSheet(into: key))),
              ])),
        ),
      ),
      children: [
        if (open && tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Text(empty, style: TextStyle(fontSize: 14.5, height: 1.4, color: p.sub)),
          ),
        if (open)
          for (final t in tasks)
            TaskLine(t, key: ValueKey(t.id), showPrio: showPrio, onDone: () {}),
      ],
    );
  }
}

/// Le filtre du To do : « Tout » et « Aucun », puis une case par priorité, avec ce qu'elle porte. On coche ce qu'on veut voir ;
/// le menu reste ouvert pour en cocher plusieurs. L'entonnoir est en couleur quand des tâches
/// sont cachées.
class _PrioFilter extends StatelessWidget {
  final List<Task> tasks; // tout le To do, montré ou non
  final bool today;
  const _PrioFilter(this.tasks, {this.today = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final priorities = today ? store.todayPrios : store.shownPrios;
    final hides = tasks.any((t) => !priorities.contains(t.prio) ||
        (today && !store.todayKinds.contains(t.repeats ? 1 : 0)));
    Set<int> flip(Set<int> items, int value) =>
        items.contains(value) ? ({...items}..remove(value)) : {...items, value};
    return MenuAnchor(
      consumeOutsideTap: true, // l'appui qui ferme le menu ne touche rien d'autre
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.card),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.line))),
      ),
      menuChildren: [
        // Tout ou rien, d'un appui.
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
          child: Row(children: [
            for (final (name, on) in const [('Tout', true), ('Aucun', false)]) ...[
              if (!on) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    if (today) {
                      store.setTodayFilter(on ? {0, 1, 2, 3} : {}, {0, 1});
                    } else {
                      store.showAllPrios(on);
                    }
                  },
                  style: OutlinedButton.styleFrom(
                      foregroundColor: p.ink,
                      side: BorderSide(color: p.line, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 40)),
                  child: Text(name,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ]),
        ),
        Divider(height: 1, thickness: 1, color: p.line),
        for (var i = 0; i < prioNames.length; i++)
          CheckboxMenuButton(
            value: priorities.contains(i),
            closeOnActivate: false,
            onChanged: (_) {
              HapticFeedback.selectionClick();
              if (today) {
                store.setTodayFilter(flip(priorities, i), store.todayKinds);
              } else {
                store.togglePrio(i);
              }
            },
            trailingIcon: Text('${tasks.where((t) => t.prio == i).length}',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.sub)),
            child: Padding(
              padding: const EdgeInsets.only(left: 4, right: 22),
              // L'étiquette garde sa largeur, même quand les deux boutons élargissent le menu.
              child: Align(alignment: Alignment.centerLeft, child: PrioChip(i)),
            ),
          ),
        if (today) ...[
          Divider(height: 1, color: p.line),
          for (final i in [0, 1])
            CheckboxMenuButton(
              value: store.todayKinds.contains(i),
              closeOnActivate: false,
              onChanged: (_) => store.setTodayFilter(priorities, flip(store.todayKinds, i)),
              trailingIcon: Text('${tasks.where((t) => t.repeats == (i == 1)).length}'),
              child: Text(i == 0 ? 'Ponctuelles' : '↻ Récurrentes'),
            ),
        ],
      ],
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: today ? 'Filtrer Today' : 'Filtrer par priorité',
        icon: Icon(Icons.filter_alt_rounded,
            size: 21, color: hides ? const Color(0xFF3B82F6) : p.sub),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
      ),
    );
  }
}

/// Cocher une tâche qui compte : on ne dit pas « fait », on dit combien. Le nombre est
/// gardé jour par jour, et c'est lui que lisent les KPI.
class CountSheet extends StatefulWidget {
  final Task task;
  final DateTime day;
  final String? idea;
  const CountSheet(this.task, this.day, {super.key,this.idea});
  @override
  State<CountSheet> createState() => _CountSheetState();
}

class _CountSheetState extends State<CountSheet> {
  // Avec des sous-tâches (les vidéos du jour), le compte ne dépasse pas leur nombre : il dit
  // combien on en coche, aujourd'hui comme un jour passé.
  late final bool past = ymd(widget.day) != ymd(DateTime.now());
  late final int? limit = past
      ? (widget.task.blankDaily ? widget.task.subsOn(widget.day).length : null)
      : (widget.task.subs.isNotEmpty ? widget.task.subs.length : null);
  // Ouvert pour cocher : on part de 1, pas de zéro, et d'une de plus si des sous-tâches le sont.
  late int n = () {
    final had = widget.task.countOn(widget.day);
    if (limit != null && !past) return (had + 1).clamp(1, limit!).toInt();
    return had > 0 ? had : 1;
  }();

  void done() {
    if(n>0 && widget.idea!=null && !widget.task.archiverIdee(widget.idea!,ymd(widget.day))){
      Navigator.of(context).pop(false);
      return;
    }
    store.setCount(widget.task, n, day: widget.day);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    final c = taskLook(t).$2;
    final goal = t.countGoal;
    Widget step(int d, IconData icon) => IconButton(
          onPressed: () => setState(() => n = (n + d).clamp(0, limit ?? 999).toInt()),
          icon: Icon(icon, size: 30, color: c),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t.title,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
      const SizedBox(height: 2),
      Text(
          limit != null
              ? '${t.countAsk} ? (sur $limit)'
              : goal > 0
                  ? '${t.countAsk} ? (objectif : $goal)'
                  : '${t.countAsk} ?',
          style: TextStyle(fontSize: 14, color: p.sub)),
      const SizedBox(height: 16),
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
      // Les raccourcis qui évitent de taper trente fois sur le plus : jusqu'à 50 pour le
      // micro-trottoir, où l'on aborde beaucoup de monde ; jusqu'à 10 pour le reste.
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in {
          if (limit != null && limit! <= 6)
            for (var i = 1; i <= limit!; i++) i
          else
            ...(typeOf(t) == 'micro' ? const [1, 5, 10, 20, 50] : const [1, 2, 5, 10])
                .where((v) => limit == null || v < limit!),
          if (goal > 0) goal,
        }.toList()
          ..sort())
          Pick('$v', n == v, () => setState(() => n = v), color: c),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Annuler', style: TextStyle(color: p.sub))),
        const Spacer(),
        FilledButton(onPressed: done, child: const Text('Enregistrer')),
      ]),
      const SizedBox(height: 6),
    ]);
  }
}

/// Coche une tâche : d'un geste si elle dit juste oui ou non, par la fenêtre du compte si
/// elle demande un nombre.
Future<void> tickTask(BuildContext context, Task t, {DateTime? day}) async {
  final d = day ?? DateTime.now();
  String? choice;
  if (!store.isDone(t,d) && ymd(d)==ymd(DateTime.now()) && !t.sujetSuivi(d) &&
      (t.faceCam || t.suggestions.isNotEmpty)) {
    if(t.faceCam){
      final videos=await sheet<Set<String>>(context,Idees(task:t),fixe:true);
      if(videos==null || !context.mounted || store.isDone(t,d) || ymd(d)!=ymd(DateTime.now()))return;
      if(t.archiverVideos(videos,ymd(d)))store.setCount(t,videos.length,day:d);
      return;
    }
    final result=await sheet<String>(context, Idees(task:t),fixe:true);
    if(result==null || !context.mounted || store.isDone(t,d))return;
    if(result.isNotEmpty)choice=result;
  }
  if (t.counts && !store.isDone(t, d)) {
    await sheet<bool>(context, CountSheet(t, d,idea:choice));
    return;
  }
  if(choice!=null && !t.archiverIdee(choice,ymd(d)))return;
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
                  '${task.counts && counted > 0 ? '  ·  ${task.countSay(counted)}' : ''}',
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
  final bool showPrio; // son étiquette de priorité au bout de la ligne
  const TaskLine(this.task, {required this.onDone, this.showPrio = false, super.key});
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
    if (t.fromPublier) return VideoLine(t, showPrio: widget.showPrio);
    final k = typeOf(t);
    final (icon, c) = taskLook(t);
    final done = store.isDone(t);
    final showGuide = !done && !t.whole && t.meta['formatIdees'] != null;
    final now = DateTime.now();
    final fields = filledFields(t);
    final own = Texts.ofTask(t);
    // Ce qui s'écrit à la main : les textes de la tâche (le micro-trottoir, la maxime, la
    // vidéo seule, l'appel), ou ceux de chacune de ses vidéos. Une fois tous là, chaque carte
    // a son crayon : plus besoin du formulaire entier.
    final scripted = hasScript(k);
    final ownWrite =
        (scripted && !own.full && (t.subs.isEmpty || k != 'video' || own.any)) ||
            typeFields.containsKey(k);
    Future<void> write([Sub? s, String? only]) async {
      await sheet<bool>(context, TextsSheet(t, sub: s, only: only));
      if (!mounted) return;
      setState(() {
        if (s != null && Texts.ofSub(s, k).any) openSubs.add(s.title);
      });
      widget.onDone();
    }

    Future<void> validate() async {
      HapticFeedback.mediumImpact();
      // La ligne s'en va quand la tâche est faite : on garde de quoi le dire après.
      final says = ScaffoldMessenger.of(context);
      final refresh = widget.onDone;
      final before = t.countOn(now);
      await tickTask(context, t);
      if (mounted) setState(() {});
      refresh();
      if (!done && store.isDone(t)) {
        // « Annuler » : la tâche qui compte retrouve son compte d'avant.
        saidDone(says, t, () {
          t.counts ? store.setCount(t, before) : store.toggleDone(t);
          refresh();
        });
      }
    }
    return Column(children: [
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
          child: Row(children: [
            IconButton(
              onPressed: validate,
              icon: Icon(
                  done
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: done ? const Color(0xFF22C55E) : c,
                  size: 25),
              visualDensity: VisualDensity.compact,
            ),
            TypeDot.of(t, size: 30),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titreDuJour(t, now, store.tasks),
                    maxLines: open ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? p.sub : p.ink)),
                if (t.repeats) ThemeLine(t, now),
              ]),
            ),
            // Posée un jour à venir, elle attend ici : son jour se lit sur sa ligne.
            if (!t.repeats && (t.pickedOn ?? '').compareTo(ymd(now)) > 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(shortDay(dateOf(t.pickedOn!)),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.sub)),
              ),
            if (t.runs) Padding(padding: const EdgeInsets.only(left: 6), child: DeadlineChip(t)),
            if (t.counts)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                    t.countGoal > 0
                        ? '${t.countOn(now)}/${t.countGoal}'
                        : '${t.countOn(now)}',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: done ? const Color(0xFF16A34A) : p.sub)),
              ),
            // Ouverte, son rythme et sa priorité se lisent juste dessous : la place va à la corbeille.
            if (t.repeats && !open)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.autorenew_rounded,
                    semanticLabel: 'Récurrente', size: 16, color: p.sub),
              ),
            if (t.subs.isNotEmpty && !t.counts)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                    t.repeats ? '${t.subsDoneOn(now)}/${t.subs.length}' : t.progress,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: p.sub)),
              ),
            if (t.call)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.priority_high_rounded, size: 18, color: prioColors[0]),
              ),
            if (open)
              TaskBin(t)
            else if (widget.showPrio)
              Padding(padding: const EdgeInsets.only(left: 8), child: PrioChip(t.prio)),
          ]),
        ),
      ),
      // Déplié : ce qu'il y a à savoir, et rien d'autre.
      if (open)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t.repeats && !done) ThemeButton(t, now),
            if (showGuide) Fiche(t, key: ValueKey(t.id)),
            // Une tâche à idées dit déjà ce qu'elle est : pas de redite.
            if (!showGuide || t.repeats) Wrap(spacing: 6, runSpacing: 6, children: [
              if (!showGuide) InfoChip(icon, looks[lookOf(t)]!.$1, c, tint: true),
              if (t.repeats) InfoChip(Icons.autorenew_rounded, cap(t.repeatLabel), p.sub),
              if (!showGuide && t.source.isNotEmpty)
                InfoChip(Icons.chat_bubble_outline_rounded, t.source, p.sub),
            ]),
              const SizedBox(height: 10),
              PrioPicks(t.prio, (i) {
                HapticFeedback.selectionClick();
                final was = t.priority;
                if (t.prio == i) return;
                store.setPrio(t, i);
                sayUndo(ScaffoldMessenger.of(context), '${prioNames[i]} : ${t.title}',
                    () => store.setPrio(t, was));
              }),
            // Ce que la tâche porte elle-même : le script du jour, son hook, sa description.
            if (own.any) ...[
              const SizedBox(height: 2),
              TextCards(own, c, onEdit: (key) => write(null, key)),
            ],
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
                final shown = openSubs.contains(s.title);
                // Cochée aujourd'hui : la case d'une tâche qui revient repart de zéro chaque jour.
                final ticked = t.subDoneOn(s, now);
                void fold() => setState(
                    () => shown ? openSubs.remove(s.title) : openSubs.add(s.title));
                void tick() {
                  HapticFeedback.selectionClick();
                  final says = ScaffoldMessenger.of(context);
                  final refresh = widget.onDone;
                  store.toggleSub(t, s);
                  refresh();
                  // La dernière case cochée : la tâche est faite, elle quitte la liste.
                  if (!done && store.isDone(t)) {
                    saidDone(says, t, () {
                      store.toggleSub(t, s);
                      refresh();
                    });
                  }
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
                          // Une vidéo vide attend d'être remplie : on ouvre de quoi l'écrire.
                          onTap: x.any ? fold : (k == 'video' ? () => write(s) : tick),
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
                      if (scripted && !x.full && (k == 'video' || x.any))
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
                      child: TextCards(x, c, onEdit: (key) => write(s, key)),
                    ),
                ]);
              }),
            if ((!showGuide && t.note.trim().isNotEmpty) || t.links.isNotEmpty || t.whole) ...[
              const SizedBox(height: 8),
              TaskBody(t, hideNote: showGuide),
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
                  if(!done){await validate();return;}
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
                        '${t.countSay(t.countOn(DateTime.now()))}'
                        '${t.countGoal > 0 ? ' sur ${t.countGoal}' : ''} aujourd\'hui',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800, color: p.ink)),
                    const SizedBox(width: 8),
                    Text('Modifier',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: c,
                            decoration: TextDecoration.underline)),
                  ]),
                ),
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
              // D'une boîte à l'autre. Ce qui revient, un appel ou une échéance du jour sont
              // dans Today d'office : rien à déplacer.
              if (!t.repeats && !t.call && !Store.pressing(t))
                t.pickedToday
                    ? _Act(Icons.task_alt_rounded, 'Remettre dans To do',
                        const Color(0xFF3B82F6), () => store.toggleToday(t))
                    : _Act(Icons.wb_sunny_rounded, 'Mettre dans Today', p.accent,
                        () => store.toggleToday(t)),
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

/// La corbeille, à droite d'une tâche ouverte : pas aujourd'hui, ou plus du tout. Deux gestes
/// plutôt qu'un : refermer la tâche d'un appui au même endroit ne doit rien supprimer.
class TaskBin extends StatelessWidget {
  final Task task;
  const TaskBin(this.task, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task;
    PopupMenuItem<bool> choice(bool gone, IconData icon, String label, Color c) => PopupMenuItem(
        value: gone,
        child: Row(children: [
          Icon(icon, size: 20, color: c),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c)),
        ]));
    return PopupMenuButton<bool>(
      tooltip: 'Supprimer',
      position: PopupMenuPosition.under,
      color: p.card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.line)),
      padding: EdgeInsets.zero,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      icon: Icon(Icons.delete_outline_rounded, size: 22, color: p.sub),
      itemBuilder: (_) => [
        if (store.canSkip(t)) choice(false, Icons.event_busy_rounded, 'Pas aujourd\'hui', p.ink),
        choice(true, Icons.delete_outline_rounded, t.repeats ? 'Supprimer pour de bon' : 'Supprimer',
            prioColors[0]),
      ],
      onSelected: (gone) {
        HapticFeedback.mediumImpact();
        // La ligne s'en va : on garde de quoi le dire après.
        final says = ScaffoldMessenger.of(context);
        if (gone) {
          store.remove(t);
          sayUndo(says, 'Supprimée : ${t.title}', () => store.putBack(t));
        } else {
          sayUndo(says, 'Pas aujourd\'hui : ${t.title}', store.skipToday(t));
        }
      },
    );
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
/// `only` : une seule carte, celle dont on a touché le crayon (script, hook, description…).
class TextsSheet extends StatefulWidget {
  final Task task;
  final Sub? sub;
  final String? only;
  const TextsSheet(this.task, {this.sub, this.only, super.key});
  @override
  State<TextsSheet> createState() => _TextsSheetState();
}

class _TextsSheetState extends State<TextsSheet> {
  late final String type = typeOf(widget.task);
  late final bool scripted = hasScript(type);
  late final Texts x =
      widget.sub == null ? Texts.ofTask(widget.task) : Texts.ofSub(widget.sub!, type);
  late final String? only = widget.only;
  bool has(String key) => only == null || only == key;

  /// Les champs du type (l'appel : qui, pourquoi), que seule la tâche porte.
  late final List<(String, String, bool)> plain =
      widget.sub == null && only == null ? (typeFields[type] ?? const []) : const [];

  /// Ce qu'une conversation a ajouté d'autre sur une vidéo : ça ne se touche que par son crayon.
  late final List<(String, String)> extra = [
    for (final e in x.extras) if (e.$1 == only) e
  ];
  late final Map<String, TextEditingController> fields = {
    if (scripted) ...{
      if (has('script'))
        for (final s in schemeOf(type))
          s.$1: TextEditingController(
              text: [for (final part in x.script) if (part.$1 == s.$1) part.$3].join('\n')),
      if (has('hook')) 'hook': TextEditingController(text: x.hook),
      if (has('description')) 'description': TextEditingController(text: x.description),
    },
    for (final f in plain) f.$1: TextEditingController(text: fieldOf(widget.task, f.$1)),
    for (final e in extra) e.$1: TextEditingController(text: e.$2),
  };

  /// Le hook d'une maxime est facultatif : son champ n'est là que s'il est déjà écrit,
  /// ou une fois demandé par « + Hook ».
  late bool hookShown = !hookOptional(type) || x.hook.isNotEmpty;
  bool hookAsked = false;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    store.setTexts(
        widget.task,
        widget.sub,
        {
          for (final e in fields.entries)
            if (e.key != 'hook' || hookShown) e.key: e.value.text,
        },
        // Le script écrit d'un bloc ne cède la place à ses temps que si ce sont eux qu'on écrit.
        script: scripted && has('script'));
    Navigator.of(context).pop(true);
  }

  Widget field(String key, String label, IconData icon, Color color,
      {int lines = 1, bool focus = false}) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Seul dans la feuille, il porte déjà son nom en titre.
        if (only != key)
          Row(children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label.toUpperCase(),
                style: TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: .6, color: p.sub)),
          ]),
        TextField(
          controller: fields[key],
          autofocus: focus,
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
    final c = taskLook(widget.task).$2;
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            TypeDot.of(widget.task, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(only == null ? widget.sub?.title ?? widget.task.title : textName(only!),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
            ),
          ]),
          if (widget.sub != null || only != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  [if (only != null && widget.sub != null) widget.sub!.title, widget.task.title]
                      .join(' · '),
                  style: TextStyle(fontSize: 13.5, color: p.sub)),
            ),
          if (scripted) ...[
            if (has('script'))
              for (final s in schemeOf(type)) field(s.$1, s.$2, s.$3, s.$4, lines: 2),
            if (has('hook') && hookShown)
              field('hook', 'Hook', Icons.title_rounded, c, focus: hookAsked || only != null)
            else if (only == null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _Act(Icons.add_rounded, 'Hook', c, () {
                  setState(() {
                    hookShown = true;
                    hookAsked = true;
                  });
                }),
              ),
            if (has('description'))
              field('description', 'Description', Icons.edit_note_rounded, c,
                  lines: 3, focus: only != null),
          ],
          for (final e in extra)
            field(e.$1, e.$1, Icons.sticky_note_2_outlined, c, lines: 3, focus: true),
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

/// Le nom d'une carte de textes, d'après sa clé ; ce qu'une conversation a ajouté dit déjà le sien.
String textName(String key) =>
    const {'script': 'Script', 'hook': 'Hook', 'description': 'Description'}[key] ?? key;

/// Un rond teinté et son icône : ce qu'on fait d'un texte, sans l'écrire.
class RoundAct extends StatelessWidget {
  final IconData icon;
  final String tip;
  final Color color;
  final Color? fill; // plein, le temps de dire que c'est fait
  final VoidCallback onTap;
  const RoundAct(this.icon, this.tip, this.color, this.onTap, {this.fill, super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: tip,
        icon: Icon(icon, size: 17, color: fill == null ? color : Colors.white),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        style: IconButton.styleFrom(
            backgroundColor: fill ?? color.withValues(alpha: .13),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      );
}

/// Une carte à copier d'un geste : son icône et son nom, copier et modifier en face, le
/// contenu bien lisible dessous. Une carte par chose à coller.
class CopyCard extends StatefulWidget {
  final IconData icon;
  final String label, copy;
  final Color color;
  final VoidCallback? onEdit; // null : on ne fait que lire (l'historique)
  final Widget child;
  const CopyCard(this.icon, this.label, this.copy, this.color,
      {this.onEdit, required this.child, super.key});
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
          RoundAct(
              copied
                  ? Icons.check_rounded
                  : refused
                      ? Icons.close_rounded
                      : Icons.copy_rounded,
              copied ? 'Copié' : (refused ? 'Copie refusée' : 'Copier'),
              c,
              copy,
              fill: copied ? ok : (refused ? const Color(0xFFDC2626) : null)),
          if (widget.onEdit != null) ...[
            const SizedBox(width: 8),
            RoundAct(Icons.edit_rounded, 'Modifier', c, widget.onEdit!),
          ],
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
  final void Function(String key)? onEdit; // le crayon : quelle carte récrire
  const TextCards(this.x, this.color, {this.onEdit, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final plain = TextStyle(fontSize: 15, height: 1.45, color: p.ink);
    CopyCard card(IconData icon, String key, String text, Widget child) =>
        CopyCard(icon, textName(key), text, color,
            onEdit: onEdit == null ? null : () => onEdit!(key), child: child);
    return Column(children: [
      if (x.script.isNotEmpty)
        card(Icons.mic_rounded, 'script', x.scriptText, ScriptView(x.script)),
      if (x.hook.isNotEmpty)
        card(Icons.title_rounded, 'hook', x.hook,
             SelectableText(x.hook,
                style: TextStyle(
                    fontSize: 17, height: 1.3, fontWeight: FontWeight.w800, color: p.ink))),
      if (x.description.isNotEmpty)
        card(Icons.edit_note_rounded, 'description', x.description,
            SelectableText(x.description, style: plain)),
      for (final (label, text) in x.extras)
        card(Icons.sticky_note_2_outlined, label, text, SelectableText(text, style: plain)),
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
