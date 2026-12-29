// La page Statistiques. Elle s'ouvre sur la semaine en cours, et les flèches remontent le temps : en
// haut les filtres, puis un camembert de ce qui a été fait, ce qui ne l'a pas été, les semaines côte
// à côte, et la santé tout en bas. Un appui sur un genre de tâche filtre toute la page, un appui sur
// une barre ouvre sa semaine, et « Comparer » en met deux face à face (comparer.dart). Les calculs
// sont dans stats.dart ; même page au bureau (bureau/src/lib/Kpi.svelte).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'comparer.dart';
import 'models.dart';
import 'sante.dart';
import 'screens.dart';
import 'stats.dart';
import 'store.dart';
import 'tout.dart';
import 'ui.dart';

const _vert = Color(0xFF16A34A), _rouge = Color(0xFFEF4444), _ambre = Color(0xFFF59E0B);

/// Les deux sortes de semaine, aux couleurs qu'elles ont déjà dans les jours à venir.
const sortLooks = <String, (String, IconData, Color)>{
  'sans': ('Sans enfants', Icons.self_improvement_rounded, Color(0xFF0EA5E9)),
  'avec': ('Avec enfants', Icons.family_restroom_rounded, Color(0xFFEC4899)),
};

class KpiPage extends StatefulWidget {
  const KpiPage({super.key});
  @override
  State<KpiPage> createState() => _KpiPageState();
}

class _KpiPageState extends State<KpiPage> {
  bool month = false;
  String sort = '', family = '';
  DateTime? at; // le lundi de la semaine regardée ; null : celle en cours
  bool compare = false; // deux périodes face à face
  DateTime? vs; // le lundi de celle d'en face
  String versus = 'same'; // à quoi comparer : la même sorte de semaine, ou celle d'avant
  int? day; // le jour touché dans le graphique
  bool more = false; // les tâches faites une seule fois, dépliées

  void _set(VoidCallback f) {
    HapticFeedback.selectionClick();
    setState(() {
      f();
      day = null;
    });
  }

  void _go(Span s) => _set(() => at = Stats.anchor(s));
  void _family(String k) => _set(() => family = family == k ? '' : k);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final s = Stats();
          final span = s.pick(month: month, sort: sort, at: at);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.only(top: 4, bottom: dockSpace),
                children: [
                  _filters(s, span),
                  if (span == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
                      child: Text('Pas encore de semaine ${sort == 'avec' ? 'avec' : 'sans'} les enfants.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: Pal.of(context).sub)),
                    )
                  else if (compare)
                    Comparer(
                      s: s,
                      a: span,
                      b: s.rival(span, sort: sort, at: vs),
                      list: month ? s.months() : s.weeks(sort),
                      sort: sort,
                      family: family,
                      onA: _go,
                      onB: (b) => _set(() => vs = Stats.anchor(b)),
                      onFamily: _family,
                    )
                  else ...[
                    _period(s, span),
                    _done(s, span),
                    _shares(s, span),
                    _spans(s, span),
                    _days(s, span),
                    _rituals(s, span),
                  ],
                  if (span != null && !compare) _health(s, span),
                  Panel(children: const [
                    Padding(padding: EdgeInsets.fromLTRB(14, 10, 12, 10), child: BonusRow()),
                  ]),
                ],
              ),
            ),
          );
        },
      );

  // ---- Les filtres, tout en haut ----

  Widget _filters(Stats s, Span? span) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Segmented({'s': 'Semaine', 'm': 'Mois'}, month ? 'm' : 's',
                  (v) => _set(() => month = v == 'm'),
                  expand: true),
            ),
            const SizedBox(width: 8),
            _Chip('Comparer', Icons.compare_arrows_rounded, null, compare, () => _compare(s, span), close: compare),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(flex: 7, child: _Chip('Toutes', Icons.apps_rounded, null, sort.isEmpty, () => _sort(''))),
            for (final e in sortLooks.entries) ...[
              const SizedBox(width: 6),
              Expanded(
                  flex: 11,
                  child: _Chip(e.value.$1, e.value.$2, e.value.$3, sort == e.key, () => _sort(e.key))),
            ],
          ]),
          if (family.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: _Chip(families[family]!.name, families[family]!.icon, families[family]!.color, true,
                  () => _family(family),
                  close: true),
            ),
          ],
        ]),
      );

  void _sort(String v) => _set(() => sort = v);

  /// En face, d'office : la semaine à laquelle celle-ci se comparait déjà.
  void _compare(Stats s, Span? span) => _set(() {
        compare = !compare;
        final r = span == null ? null : s.refs(span, sort);
        final b = versus == 'before' ? r?.before ?? r?.same : r?.same ?? r?.before;
        vs = b == null ? null : Stats.anchor(b);
      });

  /// La période regardée, entre ses deux flèches.
  Widget _period(Stats s, Span span) {
    final p = Pal.of(context);
    final l = month ? s.months() : s.weeks(sort);
    final i = l.indexOf(span);
    final kids = s.kidsOn(span.from);
    final look = sortLooks[kids ? 'avec' : 'sans']!;
    Widget arrow(IconData icon, String tip, int to) => IconButton(
        tooltip: tip,
        onPressed: to < 0 || to >= l.length ? null : () => _go(l[to]),
        icon: Icon(icon, size: 30, color: to < 0 || to >= l.length ? p.line : p.ink));
    final when = whenOf(s, span);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
      child: Row(children: [
        arrow(Icons.chevron_left_rounded, month ? 'Le mois d\'avant' : 'La semaine d\'avant', i - 1),
        Expanded(
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(span.label,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.ink)),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (when != null)
                  Text(when, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.sub)),
                if (!month) ...[
                  Text('  ·  ', style: TextStyle(fontSize: 13.5, color: p.sub)),
                  Icon(look.$2, size: 17, color: look.$3),
                  const SizedBox(width: 4),
                  Text(look.$1,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.sub)),
                ],
              ]),
            ),
          ]),
        ),
        arrow(Icons.chevron_right_rounded, month ? 'Le mois d\'après' : 'La semaine d\'après', i + 1),
      ]),
    );
  }

  // ---- Ce qui a été fait ----

  Widget _done(Stats s, Span span) {
    final p = Pal.of(context);
    final by = s.byFamily(span, sort);
    final total = by.values.fold(0, (a, b) => a + b);
    final pts = family.isEmpty ? total : by[family] ?? 0;
    final r = s.refs(span, sort);
    final refs = [
      if (r.same != null)
        ('same', 'Dernière ${s.kidsOn(span.from) ? 'avec' : 'sans'} enfants', r.same!),
      if (r.before != null)
        ('before', month ? _capMonth(r.before!) : 'Semaine d\'avant', r.before!),
    ];
    final chosen = refs.isEmpty ? null : refs.firstWhere((x) => x.$1 == versus, orElse: () => refs.first);
    final ref = chosen == null ? null : s.byFamily(s.fair(span, chosen.$3).b, sort);
    return Panel(header: const PanelHead('Ce que j\'ai fait', icon: Icons.donut_large_rounded, color: _vert), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Donut(
              [for (final e in by.entries) (e.key, e.value, families[e.key]!.color)],
              size: 164,
              thick: 25,
              center: '$pts',
              under: family.isEmpty ? (pts > 1 ? 'points' : 'point') : families[family]!.name,
              only: family,
              onTap: _family,
              id: '${span.from}$month$sort',
              label: by.entries.map((e) => '${families[e.key]!.name} ${e.value}').join(', '),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (refs.isEmpty)
                  Text(month ? 'Premier mois compté' : 'Première semaine comptée',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.sub)),
                for (final (i, x) in refs.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _versus(
                      x.$2,
                      pts,
                      s.points(s.fair(span, x.$3).b, sort: sort, family: family),
                      span.running ? s.points(x.$3, sort: sort, family: family) : null,
                      refs.length > 1 && x.$1 == chosen!.$1,
                      refs.length > 1 ? () => _set(() => versus = x.$1) : null),
                ],
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (total == 0)
            Text('Rien de compté.', style: TextStyle(fontSize: 14, color: p.sub))
          else
            // Le détail, genre par genre : ses points, et ce qui a changé depuis l'autre période.
            LayoutBuilder(builder: (context, box) {
              final w = (box.maxWidth - 8) / 2;
              return Wrap(spacing: 8, runSpacing: 6, children: [
                for (final e in by.entries)
                  SizedBox(width: w, child: _legend(e.key, e.value, ref == null ? null : e.value - (ref[e.key] ?? 0))),
              ]);
            }),
        ]),
      ),
    ]);
  }

  static String _capMonth(Span s) => s.label.split(' ').first;

  /// Ce qui a changé : une flèche et l'écart, puis à quoi il se compare. `whole` : le total de
  /// l'autre, quand elle n'est comptée que jusqu'au même jour.
  Widget _versus(String name, int pts, int other, int? whole, bool on, VoidCallback? tap) {
    final p = Pal.of(context);
    return GestureDetector(
      onTap: tap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? p.accent : p.line, width: on ? 1.5 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Delta(pts - other, 17),
          const SizedBox(height: 1),
          Text(name, maxLines: 2, style: TextStyle(fontSize: 12.5, height: 1.2, color: p.sub)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('$other pt${other > 1 ? 's' : ''}${whole == null ? '' : ' au même jour'}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
          ),
          if (whole != null && whole != other) Text('$whole en tout', style: TextStyle(fontSize: 12.5, color: p.sub)),
        ]),
      ),
    );
  }

  /// Une ligne de la légende : l'icône du genre, son nom, ses points, l'écart.
  Widget _legend(String k, int pts, int? diff) {
    final p = Pal.of(context);
    final f = families[k]!;
    final on = family == k, off = family.isNotEmpty && !on;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _family(k),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: off ? .45 : 1,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? f.color : p.line, width: on ? 1.5 : 1)),
            child: Row(children: [
              Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: f.color, borderRadius: BorderRadius.circular(9)),
                  child: Icon(f.icon, size: 18, color: Colors.white)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink)),
                  // Écrit gros sur le téléphone, il rapetisse plutôt que de déborder.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('$pts pt${pts > 1 ? 's' : ''}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.ink)),
                      if (diff != null && diff != 0) ...[const SizedBox(width: 8), Delta(diff, 12.5)],
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  // ---- Fait ou pas, et dans quelle catégorie ----

  Widget _shares(Stats s, Span span) {
    final p = Pal.of(context);
    final t = s.tally(span, sort: sort, family: family);
    final id = '${span.from}$month$sort$family';
    Widget line(IconData icon, Color c, String name, int n) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(children: [
            Icon(icon, size: 18, color: c),
            const SizedBox(width: 6),
            Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: p.ink))),
            Text('$n', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: p.ink)),
          ]),
        );
    Widget card(String title, Widget donut, List<Widget> lines, EdgeInsets margin) => Panel(
          margin: margin,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 10),
                Center(child: donut),
                const SizedBox(height: 6),
                ...lines,
              ]),
            ),
          ],
        );
    final states = [
      ('full', t.full, 'Faites', Icons.check_circle_rounded, const Color(0xFF22C55E)),
      ('part', t.part, 'En partie', Icons.timelapse_rounded, _ambre),
      ('missed', t.missed, 'Pas faites', Icons.cancel_rounded, _rouge),
    ];
    final order = [for (final c in cats) if ((t.byCat[c] ?? 0) > 0) c];
    // Un pourcentage ne dit quelque chose que si des tâches étaient attendues ces jours-là.
    final tracked = t.rituals.isNotEmpty;
    return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: card(
            'Fait ou pas',
            Donut([for (final x in states) (x.$1, x.$2, x.$5)],
                size: 116,
                thick: 17,
                center: tracked ? '${(100 * t.done / t.all).round()} %' : '–',
                under: tracked ? 'fait' : 'pas suivi',
                id: id,
                label: states.map((x) => '${x.$3} ${x.$2}').join(', ')),
            [for (final x in states) if (x.$2 > 0 || x.$1 != 'part') line(x.$4, x.$5, x.$3, x.$2)],
            const EdgeInsets.fromLTRB(16, 6, 4, 6)),
      ),
      Expanded(
        child: card(
            'Par catégorie',
            Donut([for (final c in order) (c, t.byCat[c]!, domainOf(c))],
                size: 116,
                thick: 17,
                center: '${t.done}',
                under: t.done > 1 ? 'tâches' : 'tâche',
                id: id,
                label: order.map((c) => '$c ${t.byCat[c]}').join(', ')),
            [for (final c in order) line(iconOf(c), domainOf(c), c, t.byCat[c]!)],
            const EdgeInsets.fromLTRB(4, 6, 16, 6)),
      ),
    ]));
  }

  // ---- Les semaines (ou les mois) côte à côte ----

  String get _of => family.isEmpty ? 'Points' : 'Points · ${families[family]!.name}';

  Widget _spans(Stats s, Span span) {
    final p = Pal.of(context);
    final all = month ? s.months() : s.weeks(sort);
    const n = 8;
    // Les huit dernières ; plus loin dans le passé, la fenêtre commence à celle qu'on regarde.
    final i = all.indexOf(span);
    final l = all.length - i <= n ? all.sublist(max(0, all.length - n)) : all.sublist(i, i + n);
    final cols = [
      for (final w in l)
        () {
          final (sans, avec) = month ? s.bySort(w, family: family) : (0, 0);
          final v = month ? 0 : s.points(w, family: family);
          final kids = !month && s.kidsOn(w.from);
          return Col(
            month ? shortMonth(w.from) : '${w.from.day}/${w.from.month}',
            month
                ? [
                    if (sort != 'avec') (sans, sortLooks['sans']!.$3),
                    if (sort != 'sans') (avec, sortLooks['avec']!.$3),
                  ]
                : [(v, sortLooks[kids ? 'avec' : 'sans']!.$3)],
            on: w == span,
          );
        }()
    ];
    return Panel(
        header: PanelHead(month ? 'Mois après mois' : 'Semaine après semaine',
            subtitle: _of, icon: Icons.bar_chart_rounded, color: p.accent),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
            child: Columns(cols, focus: true, onTap: (i) => _go(l[i])),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Column(children: [
              for (final e in sortLooks.entries)
                if (sort.isEmpty || sort == e.key)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(color: e.value.$3, borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 8),
                      Icon(e.value.$2, size: 17, color: p.sub),
                      const SizedBox(width: 4),
                      Expanded(
                          child: Text(e.value.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: p.ink))),
                      if (!month)
                        if (s.level(e.key, family: family) case final x?)
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text.rich(
                                  TextSpan(children: [
                                    const TextSpan(text: 'Moyenne '),
                                    TextSpan(text: '${x.avg}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                                    const TextSpan(text: '   Record '),
                                    TextSpan(text: '${x.best}', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
                                  ]),
                                  style: TextStyle(fontSize: 13, color: p.sub)),
                            ),
                          ),
                    ]),
                  ),
            ]),
          ),
        ]);
  }

  // ---- Jour par jour ----

  Widget _days(Stats s, Span span) {
    final p = Pal.of(context);
    final l = s.byDay(span, sort: sort, family: family);
    int sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
    final best = l.isEmpty ? 0 : l.map(sum).reduce(max);
    final i = day != null && day! < l.length ? day! : l.indexWhere((m) => best > 0 && sum(m) == best);
    DateTime at(int i) => DateTime(span.from.year, span.from.month, span.from.day + i);
    return Panel(
        header: PanelHead('Jour par jour', subtitle: _of, icon: Icons.calendar_view_week_rounded, color: p.accent),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
            child: Columns([
              for (var i = 0; i < l.length; i++)
                Col(
                    month ? (i == 0 || (i + 1) % 5 == 0 ? '${i + 1}' : '') : '${dayLetters[i]} ${at(i).day}',
                    [for (final e in l[i].entries) (e.value, families[e.key]!.color)],
                    on: i == day),
            ], focus: day != null, onTap: (i) => _setDay(i)),
          ),
          // Ce qu'il y a dans la barre touchée ; d'office, le meilleur jour.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: i < 0
                ? Text('Rien de compté.', style: TextStyle(fontSize: 13, color: p.sub))
                : Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: '${day == null ? 'Meilleur jour : ' : ''}${day == null ? longDate(at(i)).toLowerCase() : longDate(at(i))}  ',
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                      TextSpan(
                          text: sum(l[i]) == 0
                              ? 'Rien de compté'
                              : l[i].entries.map((e) => '${families[e.key]!.name} ${e.value}').join('  ·  ')),
                    ]),
                    style: TextStyle(fontSize: 13, height: 1.35, color: p.sub)),
          ),
        ]);
  }

  void _setDay(int i) {
    HapticFeedback.selectionClick();
    setState(() => day = day == i ? null : i);
  }

  // ---- Ce qui revient, tenu ou raté ----

  Widget _rituals(Stats s, Span span) {
    final p = Pal.of(context);
    final t = s.tally(span, sort: sort, family: family);
    if (t.rituals.isEmpty && t.once.isEmpty) return const SizedBox.shrink();
    const cell = 20.0;
    Widget mark(String? state) => SizedBox(
          width: cell,
          child: Center(
            child: switch (state) {
              'full' => const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF22C55E)),
              'part' => const Icon(Icons.timelapse_rounded, size: 18, color: _ambre),
              'missed' => const Icon(Icons.cancel_rounded, size: 18, color: _rouge),
              _ => Container(
                  width: 5, height: 5, decoration: BoxDecoration(color: p.line, shape: BoxShape.circle)),
            },
          ),
        );
    Widget row(Task task, Widget end) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Row(children: [
            TypeDot.of(task, size: 26),
            const SizedBox(width: 8),
            Expanded(
                child: Text(task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink))),
            const SizedBox(width: 8),
            end,
          ]),
        );
    return Panel(
        header: PanelHead('Ce qui revient', subtitle: 'Fait ou pas', icon: Icons.autorenew_rounded, color: p.accent),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              if (t.rituals.isEmpty)
                Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    child: Text('Rien n\'était prévu.', style: TextStyle(fontSize: 13.5, color: p.sub)))
              else if (!month)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    for (final d in dayLetters)
                      SizedBox(
                          width: cell,
                          child: Text(d,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.sub))),
                  ]),
                ),
              for (final r in t.rituals)
                row(
                    r.task,
                    month
                        ? Row(children: [
                            SizedBox(
                              width: 78,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                    value: r.rate,
                                    minHeight: 8,
                                    backgroundColor: p.line,
                                    color: r.rate >= .8 ? const Color(0xFF22C55E) : (r.rate >= .5 ? _ambre : _rouge)),
                              ),
                            ),
                            SizedBox(
                                width: 46,
                                child: Text('${r.held}/${r.due}',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.ink))),
                          ])
                        : Row(children: [
                            for (var i = 0; i < 7; i++)
                              mark(r.days[ymd(DateTime(span.from.year, span.from.month, span.from.day + i))]),
                          ])),
            ]),
          ),
          if (t.once.isNotEmpty)
            InkWell(
              onTap: () => setState(() => more = !more),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                child: Row(children: [
                  Expanded(
                      child: Text('${t.once.length} autre${t.once.length > 1 ? 's' : ''} tâche${t.once.length > 1 ? 's' : ''} faite${t.once.length > 1 ? 's' : ''}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.ink))),
                  Icon(more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: p.sub),
                ]),
              ),
            ),
          if (more && t.once.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                for (final e in t.once)
                  row(
                      e.task,
                      Text('${dayLetters[dateOf(e.day).weekday - 1]} ${dateOf(e.day).day}',
                          style: TextStyle(fontSize: 13, color: p.sub))),
              ]),
            ),
        ]);
  }

  // ---- La santé, tout en bas ----

  /// Une ligne par case : son anneau, ses jours tenus, et ses sept jours comme pour ce qui revient.
  Widget _health(Stats s, Span span) {
    final p = Pal.of(context);
    final h = s.health(span, sort: sort);
    Widget box(int? level, Color c) => SizedBox(
          width: 20,
          child: Center(
            child: level == null
                ? Container(width: 5, height: 5, decoration: BoxDecoration(color: p.line, shape: BoxShape.circle))
                : Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                        color: level == 2 ? c : (level == 1 ? c.withValues(alpha: .18) : null),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: level > 0 ? c : p.line, width: 1.5)),
                    child: level == 0
                        ? null
                        : Icon(level == 2 ? Icons.done_all_rounded : Icons.check_rounded,
                            size: 13, color: level == 2 ? Colors.white : c),
                  ),
          ),
        );
    return Panel(
        header: const PanelHead('Santé', subtitle: 'Jours tenus', icon: Icons.spa_rounded, color: santeColor),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: h.due == 0
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    child: Text(span.running ? 'Rien de coché pour l\'instant.' : 'Pas encore suivie à ce moment-là.',
                        style: TextStyle(fontSize: 13.5, color: p.sub)))
                : Column(children: [
                    if (!month)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          for (final d in dayLetters)
                            SizedBox(
                                width: 20,
                                child: Text(d,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.sub))),
                        ]),
                      ),
                    for (final (k, name, color, icon, _) in santeKeys)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                        child: Row(children: [
                          Ring(h.held(k), h.due, color, icon),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink)),
                              Text('${h.held(k)}/${h.due}', style: TextStyle(fontSize: 13, color: p.sub)),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          if (month)
                            Text('${(100 * h.held(k) / h.due).round()} %',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: p.ink))
                          else
                            for (final level in h.days[k]!) box(level, color),
                        ]),
                      ),
                  ]),
          ),
        ]);
  }
}

/// Un anneau rempli selon ce qui a été tenu, son icône au milieu.
class Ring extends StatelessWidget {
  final int held, due;
  final Color color;
  final IconData icon;
  const Ring(this.held, this.due, this.color, this.icon, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 40,
        height: 40,
        child: CustomPaint(
          painter: _DonutPaint(
              [('on', held, color), ('off', due - held, Pal.of(context).line)], 5, '', 1, Pal.of(context).line),
          child: Icon(icon, size: 19, color: color),
        ),
      );
}

/// Un écart : une flèche verte ou rouge, et de combien.
class Delta extends StatelessWidget {
  final int d;
  final double size;
  const Delta(this.d, this.size, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(
          d == 0
              ? Icons.drag_handle_rounded
              : (d > 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded),
          size: size,
          color: d == 0 ? p.sub : (d > 0 ? _vert : _rouge)),
      Text(d == 0 ? 'Pareil' : '${d > 0 ? '+' : '−'}${d.abs()}',
          style: TextStyle(fontSize: size, height: 1.1, fontWeight: FontWeight.w900, color: d == 0 ? p.sub : p.ink)),
    ]);
  }
}

/// Quand c'était : « Cette semaine », « Semaine dernière », « Il y a 3 semaines ». Un mois ne le dit
/// que s'il est en cours.
String? whenOf(Stats s, Span span) {
  if (span.month) return span.running ? 'En cours' : null;
  return switch (s.ago(span)) { 0 => 'Cette semaine', 1 => 'Semaine dernière', final n => 'Il y a $n semaines' };
}

/// Un filtre : son icône et son nom, teinté quand il est pris. `close` : il se retire d'un appui.
class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  final bool on, close;
  final VoidCallback onTap;
  const _Chip(this.label, this.icon, this.color, this.on, this.onTap, {this.close = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = color ?? p.accent;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: on ? c.withValues(alpha: .18) : p.card,
            border: Border.all(color: on ? c : p.line, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 18, color: on ? c : p.sub),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 13.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: p.ink)),
              if (close) ...[const SizedBox(width: 6), Icon(Icons.close_rounded, size: 17, color: p.ink)],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Un camembert, troué pour laisser lire son total. `only` : la seule part restée vive.
class Donut extends StatelessWidget {
  final List<(String, int, Color)> parts;
  final double size, thick;
  final String center, under, only, id, label;
  final ValueChanged<String>? onTap;
  const Donut(this.parts,
      {required this.size,
      required this.thick,
      required this.center,
      required this.under,
      required this.id,
      required this.label,
      this.only = '',
      this.onTap,
      super.key});

  /// La part sous le doigt, ou rien : au milieu, ou dehors.
  String? _hit(Offset at) {
    final d = at - Offset(size / 2, size / 2);
    if (d.distance > size / 2 + 6 || d.distance < size / 2 - thick - 8) return null;
    final total = parts.fold(0, (a, x) => a + x.$2);
    var turn = (atan2(d.dy, d.dx) + pi / 2) / (2 * pi);
    if (turn < 0) turn += 1;
    var seen = 0.0;
    for (final x in parts) {
      seen += x.$2 / max(1, total);
      if (turn <= seen) return x.$1;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(
      label: label,
      child: GestureDetector(
        onTapUp: onTap == null
            ? null
            : (e) {
                final k = _hit(e.localPosition);
                if (k != null) onTap!(k);
              },
        child: SizedBox(
          width: size,
          height: size,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(id),
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 480),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) =>
                CustomPaint(painter: _DonutPaint(parts, thick, only, v, p.line), child: child),
            child: Center(
              child: ExcludeSemantics(
                child: Padding(
                  padding: EdgeInsets.all(thick + 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(center,
                          style: TextStyle(
                              fontSize: size * .27, height: 1.05, fontWeight: FontWeight.w900, color: p.ink)),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(under,
                          style: TextStyle(
                              fontSize: size > 140 ? 14 : 12.5, fontWeight: FontWeight.w700, color: p.sub)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DonutPaint extends CustomPainter {
  final List<(String, int, Color)> parts;
  final double thick, t;
  final String only;
  final Color line;
  _DonutPaint(this.parts, this.thick, this.only, this.t, this.line);

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.width - thick) / 2;
    final box = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thick;
    final l = [for (final x in parts) if (x.$2 > 0) x];
    final total = l.fold(0, (a, x) => a + x.$2);
    if (total == 0) {
      canvas.drawArc(box, 0, 2 * pi, false, brush..color = line);
      return;
    }
    // Deux points de vide entre deux parts ; une part seule fait le tour entier.
    final gap = l.length > 1 ? 2.5 / r : 0.0;
    var from = -pi / 2;
    for (final (k, n, c) in l) {
      final full = 2 * pi * t * n / total;
      canvas.drawArc(box, from + gap / 2, max(full - gap, .012), false,
          brush..color = only.isEmpty || only == k ? c : c.withValues(alpha: .22));
      from += full;
    }
  }

  @override
  bool shouldRepaint(_DonutPaint o) => true;
}

/// Une barre : son nom dessous, ses morceaux empilés, `on` si c'est celle qu'on regarde. `other` :
/// celle d'en face, en gris juste à côté.
class Col {
  final String label;
  final List<(int, Color)> parts;
  final bool on;
  final int? other;
  const Col(this.label, this.parts, {this.on = false, this.other});
  int get total => parts.fold(0, (a, x) => a + x.$1);
}

/// Le gris de la période d'en face, quand on en compare deux.
Color facing(Pal p) => Color.lerp(p.sub, p.card, .45)!;

/// Des barres côte à côte. `focus` : celle qu'on regarde reste vive, les autres s'effacent un peu.
class Columns extends StatelessWidget {
  final List<Col> cols;
  final bool focus;
  final ValueChanged<int> onTap;
  const Columns(this.cols, {this.focus = false, required this.onTap, super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Semantics(
          label: cols.where((c) => c.total > 0).map((c) => '${c.label} ${c.total}').join(', '),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) => onTap((e.localPosition.dx / box.maxWidth * cols.length).floor().clamp(0, cols.length - 1)),
            child: SizedBox(
                height: 158,
                width: double.infinity,
                child: CustomPaint(painter: _ColumnsPaint(cols, focus, Pal.of(context)))),
          ),
        ),
      );
}

class _ColumnsPaint extends CustomPainter {
  final List<Col> cols;
  final bool focus;
  final Pal p;
  _ColumnsPaint(this.cols, this.focus, this.p);

  void _text(Canvas c, String s, Offset center, Color color, bool bold, double size) {
    final t = TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: size,
                color: color,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w600)),
        textDirection: TextDirection.ltr)
      ..layout();
    t.paint(c, center - Offset(t.width / 2, t.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (cols.isEmpty) return;
    const up = 18.0, down = 22.0;
    final base = size.height - down, h = base - up;
    final hi = max(1, cols.map((c) => max(c.total, c.other ?? 0)).reduce(max));
    canvas.drawLine(Offset(0, base), Offset(size.width, base), Paint()..color = p.line);
    final slot = size.width / cols.length;
    final two = cols.any((c) => c.other != null);
    final w = two ? min(slot * .4, 16.0) : min(slot * .66, 26.0);
    for (final (i, c) in cols.indexed) {
      final mid = slot * (i + .5);
      final x = two ? mid - w / 2 - 1 : mid;
      final dim = focus && !c.on;
      final l = [for (final q in c.parts) if (q.$1 > 0) q];
      var y = base;
      for (final (j, (n, color)) in l.indexed) {
        final top = y - h * n / hi;
        final last = j == l.length - 1;
        // Un filet de vide entre deux morceaux, un bout arrondi en haut.
        canvas.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTRB(x - w / 2, min(top + (last ? 0 : 2), y - 1), x + w / 2, y),
                topLeft: Radius.circular(last ? min(4, w / 2) : 0),
                topRight: Radius.circular(last ? min(4, w / 2) : 0)),
            Paint()..color = dim ? color.withValues(alpha: .38) : color);
        y = top;
      }
      // Peu de barres : chacune dit son total. Beaucoup : la plus haute seulement, et celle touchée.
      if (c.total > 0 && (cols.length <= 10 || c.on || (!focus && c.total == hi))) {
        _text(canvas, '${c.total}', Offset(x, y - 9), dim ? p.sub : p.ink, true, two ? 11.5 : 12.5);
      }
      if (c.other case final n? when n > 0) {
        final x2 = mid + w / 2 + 1, top = base - h * n / hi;
        canvas.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTRB(x2 - w / 2, min(top, base - 1), x2 + w / 2, base),
                topLeft: Radius.circular(min(4, w / 2)), topRight: Radius.circular(min(4, w / 2))),
            Paint()..color = facing(p).withValues(alpha: dim ? .5 : 1));
        if (cols.length <= 10) _text(canvas, '$n', Offset(x2, top - 9), p.sub, true, 11.5);
      }
      if (c.label.isNotEmpty) {
        _text(canvas, c.label, Offset(mid, size.height - 9), c.on ? p.ink : p.sub, c.on, 11.5);
      }
    }
  }

  @override
  bool shouldRepaint(_ColumnsPaint o) => true;
}
