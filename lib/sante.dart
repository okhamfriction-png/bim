// Santé du jour : cinq cases par jour, comptées à part des points de la semaine. Chaque case vaut
// un panier au premier appui, deux au deuxième.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'store.dart';
import 'ui.dart';

const santeColor = Color(0xFF22C55E);
const santeP = Color(0xFF22C55E); // physique
const santeM = Color(0xFF8B5CF6); // mentale
// Colonnes : (clé, libellé, couleur, icône en tête de colonne, règle à tenir).
// La règle s'affiche quand on touche l'icône.
const _keys = [
  ('p', 'Santé physique', santeP, Icons.favorite_rounded,
      'Macros tenues sur la journée : ce qui était prévu, rien de plus.'),
  ('m', 'Santé mentale', santeM, Icons.psychology_rounded,
      'Main et bouche tenues toute la journée.'),
  ('r', 'Réveil', Color(0xFFF59E0B), Icons.alarm_rounded,
      'Debout à l\'heure prévue, sans repousser le réveil.'),
  ('l', 'Lecture', Color(0xFF0EA5E9), Icons.menu_book_rounded,
      'Lire dans la journée, même quelques pages.'),
  ('t', 'Téléphone', Color(0xFF14B8A6), Icons.smartphone_rounded,
      'Téléphone tenu : pas de scroll sans raison, pas de téléphone au lit.'),
];
const _short = ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.'];
const _mois = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];

DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Une case : vide, un panier (teintée, une coche) ou deux paniers (pleine, deux coches).
/// Elle passe de l'un à l'autre en douceur.
class _Box extends StatelessWidget {
  final int level;
  final Color color;
  final VoidCallback? onTap;
  const _Box(this.level, this.color, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(
      button: onTap != null,
      value: level == 0 ? 'Pas coché' : '$level panier${level > 1 ? 's' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: switch (level) {
                    2 => color,
                    1 => color.withValues(alpha: .18),
                    _ => null,
                  },
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: level > 0 ? color : p.line, width: 2)),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: level == 0
                    ? const SizedBox.shrink()
                    : Icon(level == 2 ? Icons.done_all_rounded : Icons.check_rounded,
                        key: ValueKey(level),
                        size: level == 2 ? 19 : 21,
                        color: level == 2 ? Colors.white : color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La règle d'une colonne, quand on touche son icône.
void _rule(BuildContext context, (String, String, Color, IconData, String) k) {
  final p = Pal.of(context);
  HapticFeedback.selectionClick();
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: p.card,
      title: Row(children: [
        Icon(k.$4, size: 26, color: k.$3),
        const SizedBox(width: 10),
        Expanded(
            child: Text(k.$2.replaceAll('-\n', ''),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
      ]),
      content: Text(k.$5, style: TextStyle(fontSize: 15.5, height: 1.35, color: p.ink)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer', style: TextStyle(fontWeight: FontWeight.w800))),
      ],
    ),
  );
}

/// Une semaine de santé, du lundi au dimanche (le tableau de bord s'en sert).
/// Replié par défaut : seule la ligne du jour est affichée. Un appui sur l'en-tête montre la semaine.
class SantePanel extends StatefulWidget {
  final String sprint;
  const SantePanel(this.sprint, {super.key});
  @override
  State<SantePanel> createState() => _SantePanelState();
}

class _SantePanelState extends State<SantePanel> {
  bool open = false;
  DateTime? pick; // jour choisi à la main ; null = la veille

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final n = DateTime.now();
    final td = DateTime(n.year, n.month, n.day);
    final today = ymd(td);
    // Replié : la veille seule (c'est elle qu'on remplit), même si elle tombe la semaine d'avant.
    final eve = _plus(td, -1);
    final cur = pick ?? eve;
    final mon = Schedule.mondayOf(cur);
    final rows = open ? [for (var i = 0; i < 7; i++) _plus(mon, i)] : [cur];
    final total = store.healthTotal(ymd(mon));
    // Navigation : jour par jour quand c'est replié, semaine par semaine quand c'est déplié.
    final step = open ? 7 : 1;
    final sun = _plus(mon, 6);
    final label = open
        ? (mon.month == sun.month
            ? '${mon.day} – ${sun.day} ${_mois[sun.month - 1]}'
            : '${mon.day} ${_mois[mon.month - 1]} – ${sun.day} ${_mois[sun.month - 1]}')
        : '${_short[cur.weekday - 1]} ${cur.day} ${_mois[cur.month - 1]}';
    final next = _plus(cur, step);
    final canNext = open
        ? !Schedule.mondayOf(next).isAfter(Schedule.mondayOf(td))
        : !next.isAfter(td);
    void go(int days) => setState(() => pick = _plus(cur, days));
    Widget arrow(IconData i, VoidCallback? onTap) => IconButton(
          onPressed: onTap,
          icon: Icon(i, size: 26),
          color: p.ink,
          disabledColor: p.line,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        );
    return Panel(
      header: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => open = !open),
        child: PanelHead('Santé du jour',
            icon: Icons.spa_rounded,
            color: santeP,
            count: 'Santé : $total/${7 * healthMax * _keys.length}',
            trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: p.sub)),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: Row(children: [
            arrow(Icons.chevron_left_rounded, () => go(-step)),
            Expanded(
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: p.ink)),
            ),
            if (cur != eve)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => pick = null),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        color: santeColor.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(999)),
                    child: const Text('Hier',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800, color: santeColor)),
                  ),
                ),
              ),
            arrow(Icons.chevron_right_rounded, canNext ? () => go(step) : null),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
          child: Row(children: [
            const SizedBox(width: 62),
            for (final k in _keys)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _rule(context, k),
                  child: Tooltip(message: k.$2, child: Icon(k.$4, size: 24, color: k.$3)),
                ),
              ),
          ]),
        ),
        for (final day in rows)
          Builder(builder: (context) {
            final d = ymd(day);
            final future = d.compareTo(today) > 0;
            final now = d == ymd(eve); // la ligne en évidence : la veille
            return Opacity(
              opacity: future ? .35 : 1,
              child: Container(
                color: now ? santeColor.withValues(alpha: .10) : null,
                padding: const EdgeInsets.only(left: 14, right: 8),
                child: Row(children: [
                  SizedBox(
                    width: 62,
                    child: Text('${_short[day.weekday - 1]} ${day.day}',
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: now ? FontWeight.w900 : FontWeight.w600,
                            color: p.ink)),
                  ),
                  for (final k in _keys)
                    Expanded(
                      child: _Box(
                          store.healthLevel(d, k.$1),
                          k.$3,
                          future
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  store.cycleHealth(d, k.$1);
                                }),
                    ),
                ]),
              ),
            );
          }),
      ],
    );
  }
}

/// Chiffres de la section « Santé » du tableau de bord, sur 8 semaines.
class SanteKpi {
  static const weeks = 8;
  final List<DateTime> mondays = [];
  final Map<String, List<int>> by = {for (final k in _keys) k.$1: []}; // jours tenus par semaine
  final List<int> all = []; // jours où toutes les cases sont tenues
  final Map<String, int> streak = {}, best = {}; // série en cours et meilleure série, par case
  // Approches de rue les jours « mentale tenue » et « pas tenue » : (jours, moyenne).
  (int, double) rueHeld = (0, 0), rueMissed = (0, 0);

  SanteKpi() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final m0 = Schedule.mondayOf(now);
    for (var i = weeks - 1; i >= 0; i--) {
      final mo = _plus(m0, -7 * i);
      mondays.add(mo);
      final n = {for (final k in _keys) k.$1: 0};
      var c = 0;
      for (var j = 0; j < 7; j++) {
        final d = ymd(_plus(mo, j));
        var every = true;
        for (final k in _keys) {
          if (store.health(d, k.$1) == true) {
            n[k.$1] = n[k.$1]! + 1;
          } else {
            every = false;
          }
        }
        if (every) c++;
      }
      for (final k in _keys) {
        by[k.$1]!.add(n[k.$1]!);
      }
      all.add(c);
    }
    final days = [
      for (final e in store.schedule.events)
        if (e['sante'] is String && e['deleted'] != true) e['sante'] as String
    ]..sort();
    for (final key in _keys) {
      final k = key.$1;
      // En cours : on remonte depuis aujourd'hui (ou hier si aujourd'hui n'est pas renseigné).
      var d = store.health(ymd(today), k) == null ? _plus(today, -1) : today;
      var n = 0;
      while (store.health(ymd(d), k) == true) {
        n++;
        d = _plus(d, -1);
      }
      streak[k] = n;
      var top = 0, run = 0;
      if (days.isNotEmpty) {
        for (var x = dateOf(days.first); !x.isAfter(today); x = _plus(x, 1)) {
          run = store.health(ymd(x), k) == true ? run + 1 : 0;
          top = max(top, run);
        }
      }
      best[k] = top;
    }
    // Approches notées par jour (le jour où le bloc de rue a été coché).
    final rue = <String, int>{};
    for (final t in store.tasks) {
      if (t.deleted || t.kindOf != 'rue') continue;
      for (final s in t.subs) {
        final n = s.count('approches');
        if (n == null || s.doneAt == null) continue;
        final d = ymd(DateTime.fromMillisecondsSinceEpoch(s.doneAt!));
        rue[d] = (rue[d] ?? 0) + n;
      }
    }
    final held = <int>[], missed = <int>[];
    rue.forEach((d, n) {
      final v = store.health(d, 'm');
      if (v == true) held.add(n);
      if (v != true) missed.add(n);
    });
    double avg(List<int> l) => l.isEmpty ? 0 : l.reduce((a, b) => a + b) / l.length;
    rueHeld = (held.length, avg(held));
    rueMissed = (missed.length, avg(missed));
  }
}

/// La section « Santé » du tableau de bord.
class SanteKpiView extends StatelessWidget {
  const SanteKpiView({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final k = SanteKpi();
    String j(int n) => '$n j';
    Widget cell(String s, {Color? color, bool bold = true, TextAlign align = TextAlign.center}) =>
        Text(s,
            textAlign: align,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: color ?? p.ink));
    Widget row(List<Widget> c, {Color? bg, int first = 3}) => Container(
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(children: [
            Expanded(flex: first, child: c[0]),
            for (final w in c.skip(1)) Expanded(flex: 2, child: w),
          ]),
        );
    final ok = k.rueHeld.$1 >= 5 && k.rueMissed.$1 >= 5;
    String avg((int, double) g) =>
        g.$1 == 0 ? '–' : g.$2.toStringAsFixed(1).replaceAll('.', ',');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        header: const PanelHead('Santé',
            subtitle: 'Jours tenus sur 7, par semaine',
            icon: Icons.spa_rounded,
            color: santeP),
        children: [
          row([
            cell('Sem.', color: p.sub, align: TextAlign.left),
            for (final x in _keys) Tooltip(message: x.$2, child: Icon(x.$4, size: 19, color: x.$3)),
            cell('Tous', color: p.sub),
          ]),
          for (var i = SanteKpi.weeks - 1; i >= 0; i--)
            row([
              cell('${k.mondays[i].day}/${k.mondays[i].month}',
                  bold: i == SanteKpi.weeks - 1, align: TextAlign.left),
              for (final x in _keys) cell('${k.by[x.$1]![i]}'),
              cell('${k.all[i]}'),
            ], bg: i == SanteKpi.weeks - 1 ? santeColor.withValues(alpha: .08) : null),
        ],
      ),
      Panel(header: const PanelHead('Séries', subtitle: 'Jours tenus d\'affilée'), children: [
        row([
          const SizedBox(),
          cell('En cours', color: p.sub),
          cell('Meilleure', color: p.sub),
        ]),
        for (final x in _keys)
          row([
            cell(x.$2, color: x.$3, align: TextAlign.left),
            cell(j(k.streak[x.$1]!)),
            cell(j(k.best[x.$1]!)),
          ]),
      ]),
      Panel(
        header: const PanelHead('Santé sur 8 semaines', subtitle: 'Jours tenus par semaine'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: SizedBox(
                height: 160,
                child: CustomPaint(
                    painter: _Lines([for (final x in _keys) k.by[x.$1]!],
                        [for (final x in _keys) x.$3],
                        [for (final mo in k.mondays) '${mo.day}/${mo.month}'], p))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Wrap(spacing: 14, runSpacing: 4, children: [
              for (final x in _keys)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 6),
                      decoration:
                          BoxDecoration(color: x.$3, borderRadius: BorderRadius.circular(3))),
                  Text(x.$2, style: TextStyle(fontSize: 12.5, color: p.sub)),
                ]),
            ]),
          ),
        ],
      ),
      Panel(
        header: const PanelHead('Santé mentale et rue',
            subtitle: 'Moyenne d\'approches par jour de rue'),
        children: [
          row([
            cell('Santé mentale', color: p.sub, align: TextAlign.left),
            cell('Jours', color: p.sub),
            cell('Moyenne', color: p.sub),
          ]),
          row([
            cell('Tenue', align: TextAlign.left),
            cell('${k.rueHeld.$1}'),
            cell(ok ? avg(k.rueHeld) : '–'),
          ]),
          row([
            cell('Pas tenue', align: TextAlign.left),
            cell('${k.rueMissed.$1}'),
            cell(ok ? avg(k.rueMissed) : '–'),
          ]),
          if (!ok)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Text('Pas assez de données : il faut 5 jours dans chaque groupe.',
                  style: TextStyle(fontSize: 13, color: p.sub)),
            ),
        ],
      ),
    ]);
  }
}

/// Courbes : une ligne par case, de 0 à 7 jours.
class _Lines extends CustomPainter {
  final List<List<int>> series;
  final List<Color> colors;
  final List<String> labels;
  final Pal p;
  _Lines(this.series, this.colors, this.labels, this.p);

  @override
  void paint(Canvas c, Size s) {
    const left = 18.0, down = 18.0, up = 6.0;
    final n = labels.length;
    double x(int i) => left + 6 + (s.width - left - 24) * (n == 1 ? .5 : i / (n - 1));
    double y(num v) => up + (s.height - up - down) * (1 - v / 7);
    void text(String t, Offset at, {TextAlign align = TextAlign.center}) {
      final tp = TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontSize: 11, color: p.sub)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, Offset(at.dx - tp.width / 2, at.dy - tp.height / 2));
    }

    for (final v in [0, 7]) {
      c.drawLine(Offset(left, y(v)), Offset(s.width, y(v)), Paint()..color = p.line);
      text('$v', Offset(6, y(v)));
    }
    for (var i = 0; i < n; i++) {
      text(labels[i], Offset(x(i), s.height - 6));
    }
    for (var k = 0; k < series.length; k++) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        i == 0 ? path.moveTo(x(i), y(series[k][i])) : path.lineTo(x(i), y(series[k][i]));
      }
      c.drawPath(
          path,
          Paint()
            ..color = colors[k]
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round);
      for (var i = 0; i < n; i++) {
        c.drawCircle(Offset(x(i), y(series[k][i])), 3.5, Paint()..color = colors[k]);
      }
    }
  }

  @override
  bool shouldRepaint(_Lines o) => true;
}

/// Santé des sept derniers jours : une fenêtre qui glisse avec le temps, pas une semaine
/// du lundi au dimanche. Aujourd'hui en bas, teinté de vert, hier juste au-dessus, teinté de gris
/// bleuté ; un appui donne un panier, un deuxième en donne deux.
class SanteSept extends StatefulWidget {
  const SanteSept({super.key});
  @override
  State<SanteSept> createState() => _SanteSeptState();
}

class _SanteSeptState extends State<SanteSept> {
  /// Replié, on voit hier et aujourd'hui ; un appui sur l'en-tête ouvre les sept jours.
  bool open = false;

  /// Teinte de la ligne d'hier, pour la distinguer d'un coup d'œil de celle d'aujourd'hui.
  static const _hier = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final days = [for (var i = open ? 6 : 1; i >= 0; i--) _plus(today, -i)];
    var held = 0;
    for (final d in days) {
      for (final k in _keys) {
        held += store.healthLevel(ymd(d), k.$1);
      }
    }
    return Panel(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      header: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => open = !open),
        child: PanelHead(open ? 'Santé · 7 derniers jours' : 'Santé',
            icon: Icons.spa_rounded,
            color: santeP,
            count: '$held/${days.length * healthMax * _keys.length}',
            trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 22, color: p.sub)),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 4),
          child: Row(children: [
            const SizedBox(width: 62),
            for (final k in _keys)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _rule(context, k),
                  child: Tooltip(message: k.$2, child: Icon(k.$4, size: 23, color: k.$3)),
                ),
              ),
          ]),
        ),
        for (final day in days)
          Builder(builder: (context) {
            final d = ymd(day);
            final now = d == ymd(today);
            final hier = d == ymd(_plus(today, -1));
            return Container(
              color: now
                  ? santeColor.withValues(alpha: .10)
                  : hier
                      ? _hier.withValues(alpha: .08)
                      : null,
              padding: const EdgeInsets.only(left: 14, right: 8),
              child: Row(children: [
                SizedBox(
                  width: 62,
                  // « Aujourd'hui » tient sur une ligne, quitte à rapetisser un peu.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                        now
                            ? 'Aujourd\'hui'
                            : hier
                                ? 'Hier'
                                : '${_short[day.weekday - 1]} ${day.day}',
                        style: TextStyle(
                            fontSize: now ? 12.5 : 14.5,
                            fontWeight: now || hier ? FontWeight.w900 : FontWeight.w600,
                            color: p.ink)),
                  ),
                ),
                for (final k in _keys)
                  Expanded(
                    child: _Box(store.healthLevel(d, k.$1), k.$3, () {
                      HapticFeedback.selectionClick();
                      store.cycleHealth(d, k.$1);
                      setState(() {});
                    }),
                  ),
              ]),
            );
          }),
      ],
    );
  }
}
