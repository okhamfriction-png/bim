// Deux semaines, ou deux mois, face à face : à gauche celle qu'on regarde, à droite celle qu'on
// choisit. Un camembert chacune, puis genre par genre, jour par jour, fait ou pas, et la santé. Dans
// les barres, celle de gauche est en couleur et celle de droite en gris. Tant que l'une est en cours,
// l'autre s'arrête au même jour. Même vue au bureau (bureau/src/lib/Comparer.svelte).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'kpi.dart';
import 'sante.dart';
import 'stats.dart';
import 'ui.dart';

const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

class Comparer extends StatefulWidget {
  final Stats s;
  final Span a;
  final Span? b; // null : il n'y en a qu'une
  final List<Span> list;
  final String sort, family;
  final ValueChanged<Span> onA, onB;
  final ValueChanged<String> onFamily;
  const Comparer(
      {required this.s,
      required this.a,
      required this.b,
      required this.list,
      required this.sort,
      required this.family,
      required this.onA,
      required this.onB,
      required this.onFamily,
      super.key});
  @override
  State<Comparer> createState() => _ComparerState();
}

class _ComparerState extends State<Comparer> {
  int? day; // le jour touché

  @override
  void didUpdateWidget(Comparer old) {
    super.didUpdateWidget(old);
    if (old.a != widget.a || old.b != widget.b) day = null;
  }

  Stats get s => widget.s;
  bool get month => widget.a.month;
  String get sort => widget.sort;
  String get family => widget.family;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final b = widget.b;
    if (b == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
        child: Text('Il faut deux ${month ? 'mois' : 'semaines'} pour comparer.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: p.sub)),
      );
    }
    final f = s.fair(widget.a, b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _side(widget.a, f.a, b, p.accent, widget.onA, const EdgeInsets.fromLTRB(16, 6, 4, 6))),
          Expanded(child: _side(b, f.b, widget.a, facing(p), widget.onB, const EdgeInsets.fromLTRB(4, 6, 16, 6))),
        ]),
      ),
      _verdict(f.a, f.b, f.days),
      _families(f.a, f.b),
      _days(b),
      _kept(b, f.days),
      _health(b),
    ]);
  }

  /// Un côté : la période, ses flèches, son camembert. Un appui sur son nom les liste toutes.
  Widget _side(Span x, Span cut, Span other, Color color, ValueChanged<Span> go, EdgeInsets margin) {
    final p = Pal.of(context);
    final l = widget.list, i = l.indexOf(x);
    Span? next(int step) {
      var j = i + step;
      if (j >= 0 && j < l.length && l[j] == other) j += step; // jamais deux fois la même
      return j < 0 || j >= l.length ? null : l[j];
    }

    Widget arrow(IconData icon, String tip, Span? to) => IconButton(
        tooltip: tip,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 44),
        onPressed: to == null ? null : () => go(to),
        icon: Icon(icon, size: 27, color: to == null ? p.line : p.ink));
    final by = s.byFamily(cut, sort);
    final pts = family.isEmpty ? by.values.fold(0, (a, b) => a + b) : by[family] ?? 0;
    final whole = s.points(x, sort: sort, family: family);
    final when = whenOf(s, x), kids = sortLooks[s.kidsOn(x.from) ? 'avec' : 'sans']!;
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.sub);
    return Panel(margin: margin, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Column(children: [
          PopupMenuButton<Span>(
            tooltip: month ? 'Choisir un mois' : 'Choisir une semaine',
            color: p.card,
            constraints: const BoxConstraints(maxHeight: 420),
            initialValue: x,
            onSelected: go,
            itemBuilder: (_) => [
              for (final w in l.reversed)
                if (w != other)
                  PopupMenuItem(
                    value: w,
                    height: 44,
                    child: Row(children: [
                      if (!month) ...[
                        Icon(sortLooks[s.kidsOn(w.from) ? 'avec' : 'sans']!.$2,
                            size: 18, color: sortLooks[s.kidsOn(w.from) ? 'avec' : 'sans']!.$3),
                        const SizedBox(width: 8),
                      ],
                      Expanded(child: Text(w.label, style: TextStyle(fontSize: 14, color: p.ink))),
                      const SizedBox(width: 14),
                      Text('${s.points(w, sort: sort, family: family)}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: p.ink)),
                    ]),
                  ),
            ],
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 0, 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _swatch(color),
                  const SizedBox(width: 6),
                  Text(x.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: p.ink)),
                  Icon(Icons.expand_more_rounded, size: 19, color: p.sub),
                ]),
              ),
            ),
          ),
          SizedBox(
            height: 20,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!month) ...[Icon(kids.$2, size: 16, color: kids.$3), const SizedBox(width: 4)],
                Text(when ?? '', style: small),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            arrow(Icons.chevron_left_rounded, month ? 'Le mois d\'avant' : 'La semaine d\'avant', next(-1)),
            Flexible(
              child: FittedBox(
                child: Donut([for (final e in by.entries) (e.key, e.value, families[e.key]!.color)],
                    size: 112,
                    thick: 17,
                    center: '$pts',
                    under: pts > 1 ? 'points' : 'point',
                    only: family,
                    onTap: widget.onFamily,
                    id: '${x.from}$month$sort',
                    label: by.entries.map((e) => '${families[e.key]!.name} ${e.value}').join(', ')),
              ),
            ),
            arrow(Icons.chevron_right_rounded, month ? 'Le mois d\'après' : 'La semaine d\'après', next(1)),
          ]),
          // Arrêtée au même jour que l'autre, elle dit quand même ce qu'elle a fait en entier.
          if (cut.cut != null && whole != pts)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('$whole en tout', style: small)),
        ]),
      ),
    ]);
  }

  Widget _swatch(Color c) =>
      Container(width: 11, height: 11, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)));

  /// L'écart, et sur combien de jours il est compté.
  Widget _verdict(Span a, Span b, int? n) {
    final p = Pal.of(context);
    final d = s.points(a, sort: sort, family: family) - s.points(b, sort: sort, family: family);
    final upTo = n == null
        ? null
        : month
            ? (n == 1 ? 'Le 1er seulement' : 'Du 1er au $n')
            : (n == 1 ? 'Lundi seulement' : 'Du lundi au ${_jours[n - 1]}');
    return Panel(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Delta(d, 24),
            if (d != 0)
              Text(d.abs() > 1 ? ' points' : ' point',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
          ]),
          if (upTo != null) ...[
            const SizedBox(height: 3),
            Text('$upTo, des deux côtés',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.sub)),
          ],
        ]),
      ),
    ]);
  }

  /// Une ligne à deux barres : gauche en couleur, droite en gris, et l'écart.
  Widget _duo(IconData icon, Color color, String name, int a, int b, double la, double lb, String ta, String tb) {
    final p = Pal.of(context);
    Widget bar(double part, Color c, String text, bool strong) => LayoutBuilder(
          builder: (context, box) => Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: part == 0 ? 0 : max(3, (box.maxWidth - 46) * part),
              height: 9,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
            ),
            if (part > 0) const SizedBox(width: 6),
            Text(text,
                style: TextStyle(
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
                    color: strong ? p.ink : p.sub)),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
      child: Row(children: [
        Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, size: 19, color: Colors.white)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink))),
              Delta(a - b, 13),
            ]),
            const SizedBox(height: 2),
            bar(la, color, ta, true),
            bar(lb, facing(p), tb, false),
          ]),
        ),
      ]),
    );
  }

  Widget _families(Span a, Span b) {
    final p = Pal.of(context);
    final x = s.byFamily(a, sort), y = s.byFamily(b, sort);
    final keys = [for (final k in families.keys) if ((x[k] ?? 0) + (y[k] ?? 0) > 0) k];
    final hi = [1, ...x.values, ...y.values].reduce(max);
    return Panel(
        header: PanelHead('Genre par genre', subtitle: 'Points', icon: Icons.donut_large_rounded, color: p.accent),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: keys.isEmpty
                ? _none()
                : Column(children: [
                    for (final k in keys)
                      Semantics(
                        key: ValueKey(k), // sans elle, une barre glisserait dans la couleur du genre d'avant
                        button: true,
                        selected: family == k,
                        child: InkWell(
                          onTap: () => widget.onFamily(k),
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 150),
                            opacity: family.isEmpty || family == k ? 1 : .45,
                            child: _duo(families[k]!.icon, families[k]!.color, families[k]!.name, x[k] ?? 0, y[k] ?? 0,
                                (x[k] ?? 0) / hi, (y[k] ?? 0) / hi, '${x[k] ?? 0}', '${y[k] ?? 0}'),
                          ),
                        ),
                      ),
                  ]),
          ),
        ]);
  }

  Widget _none() => Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Text('Rien de compté.', style: TextStyle(fontSize: 13.5, color: Pal.of(context).sub)));

  /// Jour par jour, les deux côte à côte ; celle qui est finie se montre en entier.
  Widget _days(Span whole) {
    final p = Pal.of(context);
    int sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
    final x = [for (final m in s.byDay(widget.a, sort: sort, family: family)) sum(m)];
    final y = [for (final m in s.byDay(whole, sort: sort, family: family)) sum(m)];
    final n = max(x.length, y.length);
    int of(List<int> l, int i) => i < l.length ? l[i] : 0;
    final color = family.isEmpty ? p.accent : families[family]!.color;
    final i = day;
    Widget key(Color c, Span w) => Row(mainAxisSize: MainAxisSize.min, children: [
          _swatch(c),
          const SizedBox(width: 6),
          Text(month ? w.label : whenOf(s, w)!, style: TextStyle(fontSize: 13, color: p.ink)),
        ]);
    return Panel(
        header: PanelHead('Jour par jour',
            subtitle: family.isEmpty ? 'Points' : 'Points · ${families[family]!.name}',
            icon: Icons.calendar_view_week_rounded,
            color: p.accent),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
            child: Columns([
              for (var j = 0; j < n; j++)
                Col(month ? (j == 0 || (j + 1) % 5 == 0 ? '${j + 1}' : '') : dayLetters[j], [(of(x, j), color)],
                    on: j == i, other: of(y, j)),
            ], focus: i != null, onTap: (j) {
              HapticFeedback.selectionClick();
              setState(() => day = day == j ? null : j);
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: i == null
                ? Wrap(spacing: 18, runSpacing: 4, children: [key(color, widget.a), key(facing(p), whole)])
                : Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: '${month ? 'Le ${i == 0 ? '1er' : i + 1}' : _cap(_jours[i])}  ',
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
                      TextSpan(text: '${of(x, i)} contre ${of(y, i)}'),
                    ]),
                    style: TextStyle(fontSize: 13, height: 1.35, color: p.sub)),
          ),
        ]);
  }

  static String _cap(String t) => t[0].toUpperCase() + t.substring(1);

  /// Fait ou pas : la journée en cours n'y compte pas, elle n'est pas finie.
  Widget _kept(Span b, int? n) {
    final p = Pal.of(context);
    Widget half(Span x, Color c) {
      final t = s.tally(n == null ? x : x.first(n - 1), sort: sort, family: family);
      final tracked = t.rituals.isNotEmpty;
      return Expanded(
        child: Column(children: [
          Donut([
            ('full', t.full, const Color(0xFF22C55E)),
            ('part', t.part, const Color(0xFFF59E0B)),
            ('missed', t.missed, const Color(0xFFEF4444)),
          ],
              size: 104,
              thick: 15,
              center: tracked ? '${(100 * t.done / t.all).round()} %' : '–',
              under: tracked ? 'fait' : 'pas suivi',
              id: '${x.from}$month$sort$family$n',
              label: '${t.done} faites, ${t.missed} pas faites'),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _swatch(c),
            const SizedBox(width: 6),
            const Icon(Icons.check_circle_rounded, size: 17, color: Color(0xFF22C55E)),
            Text(' ${t.done}', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: p.ink)),
            const SizedBox(width: 9),
            const Icon(Icons.cancel_rounded, size: 17, color: Color(0xFFEF4444)),
            Text(' ${t.missed}', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: p.ink)),
          ]),
        ]),
      );
    }

    return Panel(
        header: PanelHead('Fait ou pas',
            subtitle: n == null ? null : 'Jusqu\'à hier', icon: Icons.task_alt_rounded, color: const Color(0xFF16A34A)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            child: Row(children: [half(widget.a, p.accent), half(b, facing(p))]),
          ),
        ]);
  }

  Widget _health(Span b) {
    final a = widget.a;
    final n = a.running || b.running ? min(s.healthDays(a), s.healthDays(b)) : null;
    final x = s.health(a, sort: sort, upTo: n), y = s.health(b, sort: sort, upTo: n);
    double part(Health h, String k) => h.due == 0 ? 0 : h.held(k) / h.due;
    String text(Health h, String k) => h.due == 0 ? '–' : '${h.held(k)}/${h.due}';
    return Panel(
        header: const PanelHead('Santé', subtitle: 'Jours tenus', icon: Icons.spa_rounded, color: santeColor),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: x.due == 0 && y.due == 0
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    child: Text('Rien de coché pour l\'instant.',
                        style: TextStyle(fontSize: 13.5, color: Pal.of(context).sub)))
                : Column(children: [
                    for (final (k, name, color, icon, _) in santeKeys)
                      _duo(icon, color, name, x.held(k), y.held(k), part(x, k), part(y, k), text(x, k), text(y, k)),
                  ]),
          ),
        ]);
  }
}
