// Santé du jour : cinq cases par jour, comptées à part des points de la semaine. Chaque case vaut
// un panier au premier appui, deux au deuxième.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'rangs.dart';
import 'store.dart';
import 'ui.dart';

const santeColor = Color(0xFF22C55E);
const santeP = Color(0xFF22C55E); // physique
const santeM = Color(0xFF8B5CF6); // mentale
// Colonnes : (clé, libellé, couleur, icône en tête de colonne, règle à tenir).
// La règle s'affiche quand on touche l'icône.
const santeKeys = [
  ('p', 'Santé physique', santeP, Icons.favorite_rounded,
      'Macros tenues sur la journée : ce qui était prévu, rien de plus.'),
  ('m', 'Santé mentale', santeM, Icons.psychology_rounded,
      'Main et bouche tenues toute la journée.'),
  ('r', 'Réveil', Color(0xFFF59E0B), Icons.alarm_rounded,
      'Debout à l\'heure prévue, sans repousser le réveil.'),
  ('l', 'Lecture', Color(0xFF0EA5E9), Icons.menu_book_rounded,
      'Lire dans la journée, même quelques pages.'),
  ('t', 'Téléphone', Color(0xFF14B8A6), Icons.no_cell_rounded,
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
            count: 'Santé : $total/${7 * healthMax * santeKeys.length}',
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
            for (final k in santeKeys)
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
                  for (final k in santeKeys)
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
    final series = seriesSante();
    var held = 0;
    for (final d in days) {
      for (final k in santeKeys) {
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
            count: '$held/${days.length * healthMax * santeKeys.length}',
            trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 22, color: p.sub)),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 2),
          child: Row(children: [
            const SizedBox(width: 62),
            for (final k in santeKeys)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _rule(context, k),
                  child: Tooltip(
                      message: k.$2,
                      child: Column(children: [
                        Icon(k.$4, size: 23, color: k.$3),
                        SerieCourte(series[k.$1]),
                      ])),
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
                for (final k in santeKeys)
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
