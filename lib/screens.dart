import 'package:flutter/material.dart';

import 'blocs.dart';
import 'evenement.dart';
import 'google.dart';
import 'models.dart';
import 'rappels.dart';
import 'store.dart';
import 'types.dart';
import 'ui.dart';

DateTime _day(DateTime d, [int plus = 0]) => DateTime(d.year, d.month, d.day + plus);

const _statusColors = {
  'tenu': Color(0xFF22C55E),
  'manque': Color(0xFFEF4444),
  'ouvert': Color(0xFFF97316),
  'attente': Color(0xFF94A3B8),
  'hors': Color(0xFF94A3B8),
};

/// La date ponctuelle du jour qui attend encore l'heure de fin de son bloc.
Map<String, dynamic>? cutToAsk(DateTime now) {
  final m = now.hour * 60 + now.minute;
  final occs = store.schedule.occs(now);
  for (final e in store.schedule.eventsOn(now)) {
    if (e['cutEnd'] != null) continue;
    if (occs.any((o) => o.block.id == e['blockId'] && o.end > m)) return e;
  }
  return null;
}

Future<void> _askCut(BuildContext context, Map<String, dynamic> e) async {
  final b = store.schedule.blocks.where((b) => b.id == e['blockId']).firstOrNull;
  final init = b?.end ?? 18 * 60;
  final t = await showTimePicker(
      context: context,
      helpText: 'Fin du bloc ce jour-là',
      initialTime: TimeOfDay(hour: init ~/ 60, minute: init % 60));
  if (t != null) store.setCut(e, t.hour * 60 + t.minute);
}

/// Question posée les jours de date ponctuelle : à quelle heure le bloc s'arrête.
class CutAsk extends StatelessWidget {
  final Map<String, dynamic> event;
  const CutAsk(this.event, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final b = store.schedule.blocks.where((b) => b.id == event['blockId']).firstOrNull;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
          color: p.accent.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent)),
      child: Row(children: [
        Expanded(
          child: Text(
              '${event['label']} à ${hm((event['start'] as num).toInt())}. '
              'À quelle heure s\'arrête ${b?.label ?? 'le bloc'} ?',
              style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _askCut(context, event), child: const Text('Choisir')),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Agenda

class _DayChip extends StatelessWidget {
  final DateTime date;
  final bool on;
  final VoidCallback onTap;
  const _DayChip(this.date, this.on, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final today = ymd(date) == ymd(DateTime.now());
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
            color: on ? p.accent.withValues(alpha: .2) : Colors.transparent,
            border: Border.all(color: on ? p.accent : p.line, width: 1.5),
            borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Text(dayLetters[date.weekday - 1],
              style: TextStyle(fontSize: 12, color: p.sub, fontWeight: FontWeight.w700)),
          Text('${date.day}',
              style: TextStyle(
                  fontSize: 16,
                  color: p.ink,
                  fontWeight: today ? FontWeight.w900 : FontWeight.w600)),
        ]),
      ),
    );
  }
}

String _range(DateTime monday) {
  final sun = _day(monday, 6);
  return monday.month == sun.month
      ? '${monday.day} – ${sun.day} ${monthNames[sun.month - 1]}'
      : '${monday.day} ${monthNames[monday.month - 1]} – ${sun.day} ${monthNames[sun.month - 1]}';
}

const _kids = Color(0xFFEC4899);
const _solo = Color(0xFF0EA5E9);
bool isKidsWeek(String w) => store.schedule.nameOf(w).toLowerCase().contains('avec');
Color weekColor(String w) => isKidsWeek(w) ? _kids : _solo;

/// Bandeau qui dit clairement si la semaine est avec ou sans enfants.
class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget item(String w) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                  color: weekColor(w).withValues(alpha: .35),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: weekColor(w), width: 1.5))),
          const SizedBox(width: 7),
          Text(store.schedule.nameOf(w),
              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
        ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(spacing: 18, runSpacing: 6, children: [item('a'), item('b')]),
    );
  }
}

/// Avec ou sans enfants, dit par une icône et une couleur : la même information que les
/// lignes teintées de la vue mois, mais lisible en vue semaine et en vue jour.
class WeekBadge extends StatelessWidget {
  final DateTime day;
  const WeekBadge(this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final w = store.schedule.weekOf(day);
    final kids = isKidsWeek(w);
    final c = weekColor(w);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c, width: 1.5),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(kids ? Icons.family_restroom_rounded : Icons.self_improvement_rounded,
            size: 18, color: c),
        const SizedBox(width: 7),
        Text(store.schedule.nameOf(w),
            style: TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w900, color: Pal.of(context).ink)),
      ]),
    );
  }
}

/// Un mois en grille : chaque ligne de semaine est teintée avec ou sans enfants.
class _MonthGrid extends StatelessWidget {
  final int year, month;
  final bool big;
  final void Function(DateTime) onDay;
  const _MonthGrid(this.year, this.month, {required this.big, required this.onDay});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = store.schedule;
    final today = ymd(DateTime.now());
    final rows = <Widget>[];
    for (var m = Schedule.mondayOf(DateTime(year, month, 1));
        m.isBefore(DateTime(year, month + 1, 1));
        m = _day(m, 7)) {
      final c = weekColor(s.weekOf(m));
      rows.add(Container(
        margin: EdgeInsets.symmetric(vertical: big ? 2.5 : 1),
        decoration: BoxDecoration(
            color: c.withValues(alpha: .2), borderRadius: BorderRadius.circular(big ? 10 : 5)),
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Builder(builder: (context) {
                final d = _day(m, i);
                if (d.month != month) return SizedBox(height: big ? 52 : 19);
                final isToday = ymd(d) == today;
                // Pastille jaune : un spectacle, noté dans Bim ou venu de Google (🎭).
                final event = s.eventsOn(d).isNotEmpty ||
                    agendas.on(d).any((e) => eventGenre('${e['t']}').genre == 'spectacle');
                final n = big ? s.occs(d).length : 0;
                final bell = big && s.remindersOn(d).any((e) => e['done'] != true);
                final meets = big ? agendas.on(d) : const <Map<String, dynamic>>[];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onDay(d),
                  child: SizedBox(
                    height: big ? 52 : 19,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: big ? 7 : 3, vertical: big ? 2 : 0),
                        decoration: BoxDecoration(
                            color: isToday ? p.ink : (event ? p.accent : null),
                            borderRadius: BorderRadius.circular(99)),
                        child: Text('${d.day}',
                            style: TextStyle(
                                fontSize: big ? 15 : 10.5,
                                fontWeight: isToday || event ? FontWeight.w900 : FontWeight.w600,
                                color: isToday ? p.bg : (event ? p.onAccent : p.ink))),
                      ),
                      if (big)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            for (var k = 0; k < n.clamp(0, 3); k++)
                              Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  decoration: BoxDecoration(
                                      color: Color.lerp(c, p.ink, .4), shape: BoxShape.circle)),
                            if (bell)
                              Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  decoration: const BoxDecoration(
                                      color: rappelColor, shape: BoxShape.circle)),
                            if (meets.isNotEmpty)
                              Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  decoration: BoxDecoration(
                                      color: agendas.colorOf('${meets.first['a']}'),
                                      borderRadius: BorderRadius.circular(1.5))),
                            if (n == 0 && !bell && meets.isEmpty) const SizedBox(height: 5),
                          ]),
                        ),
                    ]),
                  ),
                );
              }),
            ),
        ]),
      ));
    }
    return Column(children: [
      if (big)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            for (final l in dayLetters)
              Expanded(
                  child: Text(l,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800, color: p.sub))),
          ]),
        ),
      ...rows,
    ]);
  }
}

const _blockColors = [
  Color(0xFFF97316),
  Color(0xFF16A34A),
  Color(0xFF9333EA),
  Color(0xFF2563EB),
  Color(0xFF0D9488),
];
Color _blockColor(String label) =>
    _blockColors[label.codeUnits.fold<int>(0, (a, b) => a + b) % _blockColors.length];

/// L'icône d'un bloc, d'après son nom.
IconData _blockIcon(String label) {
  final l = label.toLowerCase();
  if (l.contains('sport')) return Icons.fitness_center_rounded;
  if (l.contains('rue')) return Icons.record_voice_over_rounded;
  if (l.contains('répét') || l.contains('repet') || l.contains('destiny')) {
    return Icons.theater_comedy_rounded;
  }
  if (l.contains('écri') || l.contains('ecri')) return Icons.edit_rounded;
  if (l.contains('vidéo') || l.contains('video') || l.contains('montage')) {
    return Icons.videocam_rounded;
  }
  if (l.contains('lecture')) return Icons.menu_book_rounded;
  return Icons.event_rounded;
}

/// Grille horaire façon agenda : les jours en colonnes, les heures en lignes,
/// les blocs en rectangles de couleur placés à leur heure.
class _TimeGrid extends StatelessWidget {
  final List<DateTime> days;
  final void Function(DateTime) onDay;
  final double? height; // hauteur disponible : la grille s'y ajuste pour tout montrer
  const _TimeGrid(this.days, {required this.onDay, this.height});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = store.schedule;
    final wide = days.length == 1;
    final now = DateTime.now();
    final today = ymd(now);

    // Plage d'heures affichée : au moins 8 h – 20 h, élargie à ce qui est prévu.
    var lo = 8 * 60, hi = 20 * 60;
    for (final d in days) {
      for (final o in s.occs(d)) {
        if (o.start < lo) lo = o.start;
        if (o.end > hi) hi = o.end;
      }
      for (final e in s.eventsOn(d)) {
        final st = (e['start'] as num).toInt();
        if (st < lo) lo = st;
        if (st + 90 > hi) hi = st + 90;
      }
      for (final e in agendas.on(d).where((e) => e['j'] != true)) {
        final st = (e['s'] as num).toInt(), en = (e['e'] as num).toInt();
        if (st < lo) lo = st;
        if (en > hi) hi = en;
        if (st + 30 > hi) hi = st + 30;
      }
      for (final h in s.hints(d)) {
        if (h.start < lo) lo = h.start;
        if (h.start + 30 > hi) hi = h.start + 30;
      }
      for (final e in s.remindersOn(d)) {
        final st = (e['start'] as num).toInt();
        if (st < lo) lo = st;
        if (st + 30 > hi) hi = st + 30;
      }
    }
    // L'heure qu'il est doit toujours tomber dans la plage, pour que la ligne bleue soit visible.
    final nowMin = now.hour * 60 + now.minute;
    final showNow = days.any((d) => ymd(d) == today);
    if (showNow) {
      if (nowMin < lo) lo = nowMin;
      if (nowMin + 30 > hi) hi = nowMin + 30;
    }
    const nowBlue = Color(0xFF2563EB);
    final h0 = lo ~/ 60, h1 = ((hi + 59) ~/ 60).clamp(0, 24);
    final hh = height == null
        ? 46.0
        : ((height! - (wide ? 8 : 60)) / (h1 - h0)).clamp(14.0, 80.0);
    final step = hh < 20 ? 2 : 1; // heures trop serrées : une étiquette sur deux
    final total = (h1 - h0) * hh;
    double y(int m) => (m - h0 * 60) / 60 * hh;

    Widget box(String label, Color color, int start, int end,
        {double alpha = 1, IconData? icon, VoidCallback? onTap, double inset = 0}) {
      final height = (y(end) - y(start) - 2).clamp(16.0, total);
      final size = wide ? 14.5 : 10.5;
      final tiny = height < 30;
      // Un événement Google est étroit : court, il ne dit que son nom, sur une ligne.
      final line = inset > 0 && height < 44;
      return Positioned(
        top: y(start) + 1,
        left: 2 + inset,
        right: 2,
        height: height,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(
                horizontal: wide ? 10 : 3, vertical: tiny || line ? 1 : (wide ? 6 : 3)),
            decoration: BoxDecoration(
                color: color.withValues(alpha: alpha),
                // Posé sur un créneau : un liseré le détache de ce qu'il recouvre.
                border: inset > 0 ? Border.all(color: p.card, width: 1.5) : null,
                borderRadius: BorderRadius.circular(7)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Un événement court dit son genre devant son nom ; les autres, au-dessus.
              if (icon != null && line && wide)
                Flexible(
                  child: Row(children: [
                    Icon(icon, size: 15, color: Colors.white),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: size, height: 1.15, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ]),
                )
              else ...[
              if (icon != null && !tiny)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Icon(icon, size: wide ? 18 : 14, color: Colors.white),
                ),
              Flexible(
                child: Text(wide && !line ? '$label  ·  ${hm(start)} – ${hm(end)}' : label,
                    maxLines: line && wide ? 1 : null,
                    overflow: line && wide ? TextOverflow.ellipsis : TextOverflow.fade,
                    style: TextStyle(
                        fontSize: size,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
              ],
            ]),
          ),
        ),
      );
    }

    return Column(children: [
      if (!wide)
        Padding(
          padding: EdgeInsets.zero,
          child: Row(children: [
            const SizedBox(width: 38),
            for (final d in days)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onDay(d),
                  child: Column(children: [
                    Text(dayLetters[d.weekday - 1],
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w800, color: p.sub)),
                    const SizedBox(height: 2),
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: ymd(d) == today ? p.ink : Colors.transparent,
                          shape: BoxShape.circle),
                      child: Text('${d.day}',
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: ymd(d) == today ? p.bg : p.ink)),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      const SizedBox(height: 7),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 38,
          height: total,
          child: Stack(clipBehavior: Clip.none, children: [
            for (var h = h0; h < h1; h += step)
              Positioned(
                  top: y(h * 60) - 7,
                  right: 6,
                  child: Text('$h h', style: TextStyle(fontSize: 11, color: p.sub))),
            // L'heure qu'il est, en bleu, au bout de la ligne « maintenant ».
            if (showNow)
              Positioned(
                top: y(nowMin) - 9,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                      color: nowBlue, borderRadius: BorderRadius.circular(6)),
                  child: Text('${now.hour}:${now.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                          fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
          ]),
        ),
        for (final d in days)
          Expanded(
            child: Container(
              height: total,
              decoration: BoxDecoration(
                  color: ymd(d) == today && !wide ? p.accent.withValues(alpha: .08) : null,
                  border: Border(left: BorderSide(color: p.line))),
              child: Stack(children: [
                for (var h = h0; h < h1; h++)
                  Positioned(
                      top: y(h * 60),
                      left: 0,
                      right: 0,
                      child: Container(height: 1, color: p.line)),
                for (final o in s.occs(d))
                  () {
                    final st = s.statusOf(o);
                    return box(s.labelOf(o), _blockColor(o.block.label), o.start, o.end,
                        alpha: st == 'manque' || st == 'hors' ? .4 : 1,
                        icon: st == 'tenu' ? Icons.check_circle : _blockIcon(o.block.label),
                        onTap: () => openBlock(context, o.block, occ: o));
                  }(),
                for (final e in s.eventsOn(d))
                  box('${e['label']}', const Color(0xFFCA8A04), (e['start'] as num).toInt(),
                      (e['start'] as num).toInt() + 90,
                      icon: Icons.star_rounded, onTap: () => _askCut(context, e)),
                // Google : posés en retrait, pour que le créneau qu'ils recouvrent se voie encore.
                for (final e in agendas.on(d).where((e) => e['j'] != true))
                  () {
                    final g = eventGenre('${e['t']}');
                    return box(g.name, agendas.colorOf('${e['a']}'), (e['s'] as num).toInt(),
                        (e['e'] as num).toInt(),
                        icon: reminderGenres[g.genre]?.$3,
                        inset: wide ? 96 : 9,
                        onTap: () => openGoogle(context, e));
                  }(),
                for (final (i, e) in agendas.on(d).where((e) => e['j'] == true).indexed)
                  Positioned(
                    top: 2 + i * 20,
                    left: 2,
                    right: 2,
                    height: 18,
                    child: GestureDetector(
                      onTap: () => openGoogle(context, e),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: wide ? 8 : 3),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                            color: agendas.colorOf('${e['a']}'),
                            borderRadius: BorderRadius.circular(5)),
                        child: Text('${e['t']}',
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: TextStyle(
                                fontSize: wide ? 12.5 : 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                    ),
                  ),
                for (final h in s.hints(d))
                  Positioned(
                    top: y(h.start) - (wide ? 9 : 7),
                    left: 2,
                    right: 2,
                    child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openBlock(context, h),
                    child: Row(children: [
                      Icon(Icons.family_restroom_rounded, size: wide ? 16 : 13, color: _kids),
                      Expanded(
                        child: wide
                            ? Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text('${hm(h.start)}  ${h.label}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color.lerp(_kids, p.ink, .35))),
                              )
                            : Container(height: 2, color: _kids),
                      ),
                    ]),
                    ),
                  ),
                // Rappels : une étiquette à l'heure dite (une cloche seule en vue semaine).
                for (final e in s.remindersOn(d))
                  Positioned(
                    top: (y((e['start'] as num).toInt()) - (wide ? 12 : 9)).clamp(0.0, total - 18),
                    left: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: () => openReminder(context, event: e),
                      child: Opacity(
                        opacity: e['done'] == true ? .5 : 1,
                        child: Row(children: [
                          Flexible(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                  horizontal: wide ? 9 : 2, vertical: wide ? 3 : 1),
                              decoration: BoxDecoration(
                                  color: genreOf(e).$4,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: p.card, width: 1.5)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(
                                    e['done'] == true
                                        ? Icons.check_rounded
                                        : genreOf(e).$3,
                                    size: wide ? 16 : 13,
                                    color: Colors.white),
                                if (wide)
                                  Flexible(
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Text(
                                          '${hm((e['start'] as num).toInt())}  ·  ${e['label']}',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              decoration: e['done'] == true
                                                  ? TextDecoration.lineThrough
                                                  : null)),
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                // Ligne « maintenant » : épaisse avec un point sur aujourd'hui, fine sur les autres jours.
                if (showNow && ymd(d) != today)
                  Positioned(
                    top: y(nowMin),
                    left: 0,
                    right: 0,
                    child: Container(height: 1, color: nowBlue.withValues(alpha: .35)),
                  ),
                if (ymd(d) == today) ...[
                  Positioned(
                    top: y(nowMin) - 1.5,
                    left: 0,
                    right: 0,
                    child: Container(height: 3, color: nowBlue),
                  ),
                  Positioned(
                    top: y(nowMin) - 5,
                    left: -1,
                    child: Container(
                        width: 10,
                        height: 10,
                        decoration:
                            const BoxDecoration(color: nowBlue, shape: BoxShape.circle)),
                  ),
                ],
              ]),
            ),
          ),
      ]),
    ]);
  }
}

const agendaViews = {'jour': 'Jour', 'semaine': 'Semaine', 'mois': 'Mois', 'annee': 'Année'};

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  late String view = store.agendaView;
  DateTime cursor = _day(DateTime.now());

  void shift(int d) => setState(() {
        cursor = switch (view) {
          'jour' => _day(cursor, d),
          'semaine' => _day(cursor, 7 * d),
          'mois' => DateTime(cursor.year, cursor.month + d, 1),
          _ => DateTime(cursor.year + d, 1, 1),
        };
      });

  void go(String v, DateTime d) => setState(() {
        view = v;
        cursor = d;
      });

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = store.schedule;
    final monday = Schedule.mondayOf(cursor);
    final (held, planned) = s.count(monday);
    final title = switch (view) {
      'jour' => longDate(cursor),
      'semaine' => _range(monday),
      'mois' => '${cap(monthNames[cursor.month - 1])} ${cursor.year}',
      _ => '${cursor.year}',
    };
    final body = <Widget>[];
    if (view == 'jour' || view == 'semaine') {
      // construit plus bas, ajusté à la hauteur de la fenêtre
    } else if (view == 'mois') {
      body.add(const _Legend());
      body.add(_MonthGrid(cursor.year, cursor.month, big: true, onDay: (d) => go('jour', d)));
      body.add(Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text('Point = bloc fixe · point vert = rappel · carré = Google · pastille jaune = spectacle · touche un jour pour l\'ouvrir',
            style: TextStyle(color: p.sub, fontSize: 13)),
      ));
    } else {
      body.add(const _Legend());
      for (var m = 1; m <= 12; m += 2) {
        body.add(Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final mm in [m, m + 1]) ...[
              if (mm != m) const SizedBox(width: 16),
              Expanded(
                child: GestureDetector(
                  onTap: () => go('mois', DateTime(cursor.year, mm, 1)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(cap(monthNames[mm - 1]),
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w900, color: p.ink)),
                    const SizedBox(height: 4),
                    _MonthGrid(cursor.year, mm,
                        big: false, onDay: (d) => go('mois', DateTime(d.year, d.month, 1))),
                  ]),
                ),
              ),
            ],
          ]),
        ));
      }
    }

    final grid = view == 'jour' || view == 'semaine';
    final top = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
      child: Row(children: [
        Expanded(
          child: Text('Agenda',
              style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -.5, color: p.ink)),
        ),
        if (planned > 0 && grid)
          Pill('Blocs tenus  $held / $planned', _statusColors['tenu']!,
              icon: Icons.check_circle_rounded),
        if (agendas.writable.isNotEmpty)
          IconButton(
              tooltip: 'Ajouter un événement',
              onPressed: () => openEvent(context, day: view == 'jour' ? cursor : null),
              icon: Icon(Icons.edit_calendar_rounded, color: p.accent)),
        IconButton(
            tooltip: 'Ajouter un rappel',
            onPressed: () => openReminder(context, day: view == 'jour' ? cursor : null),
            icon: const Icon(Icons.add_alert_rounded, color: rappelColor)),
        const SizedBox(width: 8),
      ]),
    );
    final tabs = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Segmented(agendaViews, view, (v) => setState(() => view = v), expand: true),
    );
    final nav = Row(children: [
      IconButton(
          tooltip: 'Précédent',
          visualDensity: VisualDensity.compact,
          onPressed: () => shift(-1),
          icon: const Icon(Icons.chevron_left)),
      Expanded(
        child: Text(cap(title),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
      ),
      TextButton(
          onPressed: () => setState(() => cursor = _day(DateTime.now())),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          child: const Text('Aujourd\'hui')),
      IconButton(
          tooltip: 'Suivant',
          visualDensity: VisualDensity.compact,
          onPressed: () => shift(1),
          icon: const Icon(Icons.chevron_right)),
    ]);

    // Semaine et jour : vue d'ensemble, tout tient dans la fenêtre.
    if (grid) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        top,
        tabs,
        Expanded(
          child: Panel(
            fill: true,
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            header: nav,
            children: [
              // Avec ou sans enfants : l'icône se voit d'un coup d'œil, comme en vue mois.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 1),
                child: Row(children: [WeekBadge(cursor)]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 8, 6),
                child: LayoutBuilder(
                  builder: (context, box) => _TimeGrid(
                      view == 'jour' ? [cursor] : [for (var i = 0; i < 7; i++) _day(monday, i)],
                      height: box.maxHeight,
                      onDay: (d) => go('jour', d)),
                ),
              ),
            ],
          ),
        ),
      ]);
    }

    return ListView(padding: const EdgeInsets.only(bottom: dockSpace), children: [
      top,
      tabs,
      const SizedBox(height: 6),
      Panel(header: nav, children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
        ),
      ]),
    ]);
  }
}

/// Déplacer un bloc dans la même semaine, quand un entretien de mission tombe à son heure.
class MoveSheet extends StatefulWidget {
  final Occ occ;
  final DateTime monday;
  const MoveSheet(this.occ, this.monday, {super.key});
  @override
  State<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<MoveSheet> {
  late int day = dateOf(widget.occ.date).weekday;
  late int start = widget.occ.start;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final o = widget.occ;
    final len = o.end - o.start;
    final late = start + len > 24 * 60;
    // Un bloc ne peut pas en recouvrir un autre.
    final clash = store.schedule
        .occs(_day(widget.monday, day - 1))
        .where((x) => x.key != o.key && x.start < start + len && start < x.end)
        .firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Déplacer « ${o.block.label} »',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text('Si un entretien de mission tombe à cette heure, dis où le remettre cette semaine.',
          style: TextStyle(color: p.sub)),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 1; i <= 7; i++)
          _DayChip(_day(widget.monday, i - 1), day == i, () => setState(() => day = i)),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        OutlinedButton(
            onPressed: () async {
              final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: start ~/ 60, minute: start % 60));
              if (t != null) setState(() => start = t.hour * 60 + t.minute);
            },
            child: Text(hm(start))),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
              late
                  ? 'Trop tard : le bloc dépasse minuit'
                  : clash != null
                      ? 'Déjà pris par ${clash.block.label} (${hm(clash.start)} – ${hm(clash.end)})'
                      : 'jusqu\'à ${hm(start + len)}',
              style: TextStyle(
                  color: late || clash != null ? _statusColors['manque'] : p.sub)),
        ),
      ]),
      const SizedBox(height: 18),
      FilledButton(
          onPressed: late || clash != null
              ? null
              : () {
                  store.move(o, ymd(_day(widget.monday, day - 1)), start);
                  Navigator.pop(context);
                },
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          child: const Text('Déplacer le bloc', style: TextStyle(fontWeight: FontWeight.w800))),
    ]);
  }
}

// ---------------------------------------------------------------- Archives

class BonusRow extends StatelessWidget {
  const BonusRow({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final n = store.bonusLeft;
    final gold = const Color(0xFFF59E0B);
    return Row(children: [
      Icon(Icons.confirmation_number_rounded, size: 19, color: n > 0 ? gold : p.sub),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
            n > 0
                ? '$n jeton${n > 1 ? 's' : ''} bonus à dépenser'
                : 'Jeton bonus : ${store.bonusProgress} / $bonusEvery pts de rue',
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: n > 0 ? FontWeight.w800 : FontWeight.w700,
                color: n > 0 ? p.ink : p.sub)),
      ),
      if (n > 0)
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: Colors.black,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14)),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Dépenser un jeton bonus ?'),
                content: Text(n > 1 ? 'Il t\'en restera ${n - 1}.' : 'C\'est ton dernier.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Dépenser')),
                ],
              ),
            );
            if (ok == true) store.spendBonus();
          },
          child: const Text('Dépenser', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
    ]);
  }
}
