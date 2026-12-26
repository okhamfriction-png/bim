// Les séries en évidence : les médailles en tête de l'ordre du jour, la fiche des rangs, et la fête quand
// un rang est atteint. Le calcul est dans series.dart ; même chose au bureau (Rangs, RangFete).
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'series.dart';
import 'store.dart';
import 'ui.dart';

/// En tête de l'ordre du jour : une médaille par objectif tenu depuis au moins sept jours. Rien avant.
class RangsBande extends StatelessWidget {
  const RangsBande({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final l = [for (final o in objectifs()) if (o.rang != null) o];
        if (l.isEmpty) return const SizedBox.shrink();
        const gap = SizedBox(width: 8);
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: l.length <= 3
              ? IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, o) in l.indexed) ...[
                    if (i > 0) gap,
                    Expanded(child: Medaille(o, seule: l.length == 1)),
                  ]
                ]))
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, o) in l.indexed) ...[
                      if (i > 0) gap,
                      SizedBox(width: o.sante ? 118 : 152, child: Medaille(o)),
                    ]
                  ]))),
        );
      });
}

/// Une médaille : pleine, aux couleurs du rang. Éteinte tant que la veille n'est pas cochée.
class Medaille extends StatelessWidget {
  final Objectif o;
  final bool seule;
  const Medaille(this.o, {this.seule = false, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final r = o.rang!;
    final on = !o.serie.attend;
    final ink = on ? Colors.white : p.ink;
    final soft = on ? Colors.white.withValues(alpha: .88) : p.sub;
    final plus = o.jours >= 14 && o.jours > r.jours ? ' · ${o.jours} j' : '';
    final duree = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(dureeSerie(o.jours),
            maxLines: 1,
            style: TextStyle(fontSize: seule ? 24 : 19, height: 1.1, fontWeight: FontWeight.w900, color: ink)));
    final sous = Text(on ? '${r.nom}$plus' : 'Hier à cocher',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: soft));
    final medal = Icon(r.icon, size: seule ? 40 : 24, color: on ? Colors.white : r.a);
    final but = Icon(o.icon, size: seule ? 26 : 20, color: on ? Colors.white : o.color);
    // Une case Santé se reconnaît à son icône ; une tâche porte son nom.
    final nom = o.sante && !seule
        ? const SizedBox.shrink()
        : Text(o.nom,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: seule ? 14 : 12, fontWeight: FontWeight.w800, color: soft));
    return Semantics(
      button: true,
      label: '${o.nom} : ${dureeSerie(o.jours)}, rang ${r.nom}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          sheet(context, const SeriesSheet());
        },
        child: Container(
          padding: EdgeInsets.fromLTRB(seule ? 14 : 11, 10, 11, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? null : Color.alphaBlend(r.a.withValues(alpha: .10), p.card),
            border: on ? null : Border.all(color: r.a, width: 1.5),
            gradient: on
                ? LinearGradient(
                    begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [r.a, r.b])
                : null,
            // À partir du mois, la médaille rayonne.
            boxShadow: on && o.index >= 3
                ? [BoxShadow(color: r.a.withValues(alpha: .45), blurRadius: 10.0 + 2 * o.index)]
                : null,
          ),
          child: seule
              ? Row(children: [
                  medal,
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [duree, sous])),
                  const SizedBox(width: 10),
                  Flexible(child: nom),
                  const SizedBox(width: 8),
                  but,
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    but,
                    const SizedBox(width: 5),
                    Expanded(child: nom),
                    medal,
                  ]),
                  const SizedBox(height: 7),
                  duree,
                  const SizedBox(height: 1),
                  sous,
                ]),
        ),
      ),
    );
  }
}

/// La fiche : chaque série, ce qui manque pour le rang suivant, et l'échelle des rangs.
class SeriesSheet extends StatelessWidget {
  const SeriesSheet({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        final top = objectifs(records: true).fold(0, (a, o) => max(a, o.record));
        return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Séries', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 6),
          const SeriesListe(),
          const SizedBox(height: 16),
          LayoutBuilder(
              builder: (context, box) => Wrap(runSpacing: 14, children: [
                    for (final r in rangs)
                      SizedBox(
                        width: box.maxWidth / 4,
                        child: Opacity(
                          opacity: top >= r.jours ? 1 : .38,
                          child: Column(children: [
                            _Rond(r, 38),
                            const SizedBox(height: 4),
                            Text(r.nom,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
                            Text(r.duree, style: TextStyle(fontSize: 12, color: p.sub)),
                          ]),
                        ),
                      ),
                  ])),
          const SizedBox(height: 14),
          Text('Un jour manqué et la série repart de zéro. La veille se coche encore aujourd\'hui.',
              style: TextStyle(fontSize: 13, height: 1.35, color: p.sub)),
        ]);
      });
}

/// La médaille ronde d'un rang.
class _Rond extends StatelessWidget {
  final Rang r;
  final double size;
  const _Rond(this.r, this.size);
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [r.a, r.b])),
        child: Icon(r.icon, size: size * .6, color: Colors.white),
      );
}

/// Les séries, une par ligne : en cours, puis ce qui reste avant le rang suivant. Aussi dans les KPI.
class SeriesListe extends StatelessWidget {
  final EdgeInsets padding;
  const SeriesListe({this.padding = EdgeInsets.zero, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final l = [for (final o in objectifs(records: true)) if (o.sante || o.record > 0) o];
    return Column(children: [
      for (final o in l)
        Padding(
          padding: padding + const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Icon(o.icon, size: 22, color: o.color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                      child: Text(o.nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink))),
                  const SizedBox(width: 8),
                  Text('${o.jours} j',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: o.jours == 0 ? p.sub : p.ink)),
                ]),
                if (o.jours > 0 && o.prochain != null) ...[
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                        value: o.jours / o.prochain!.jours,
                        minHeight: 6,
                        backgroundColor: p.line,
                        color: o.prochain!.a),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                    [
                      if (o.serie.attend) 'Hier à cocher',
                      if (o.jours > 0 && o.prochain != null)
                        '${o.prochain!.nom} dans ${o.prochain!.jours - o.jours} j',
                      if (o.record > o.jours) 'Record ${o.record} j',
                      if (o.record == 0) 'Pas encore commencée',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12.5, color: p.sub)),
              ]),
            ),
            const SizedBox(width: 10),
            SizedBox(width: 30, child: o.rang == null ? null : _Rond(o.rang!, 30)),
          ]),
        ),
    ]);
  }
}

/// Sous l'icône d'une colonne Santé : la série en cours, dès deux jours. Aux couleurs du rang ensuite.
class SerieCourte extends StatelessWidget {
  final Objectif? o;
  const SerieCourte(this.o, {super.key});
  @override
  Widget build(BuildContext context) {
    final o = this.o;
    final p = Pal.of(context);
    if (o == null || o.jours < 2) return const SizedBox(height: 15);
    return SizedBox(
      height: 15,
      child: Text('${o.jours} j',
          style: TextStyle(
              fontSize: 11.5,
              height: 1.25,
              fontWeight: FontWeight.w900,
              color: o.serie.attend ? p.sub : (o.rang?.a ?? o.color))),
    );
  }
}

/// Les séries des cinq colonnes Santé, par clé.
Map<String, Objectif> seriesSante() => {for (final o in objectifs()) if (o.sante) o.type: o};

/// Un rang atteint : la médaille arrive au milieu de l'écran, après le panier. Plus le rang est haut,
/// plus ça brille.
class RangFete extends StatefulWidget {
  const RangFete({super.key});
  @override
  State<RangFete> createState() => _RangFeteState();
}

class _RangFeteState extends State<RangFete> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  Map<String, int> prev = {};
  final vus = <String>{}; // une case décochée puis recochée ne refait pas la fête
  Timer? timer;
  Objectif? o;

  void _watch() {
    final l = objectifs();
    // Pas de fête pour ce qui arrive par la synchro d'un autre appareil.
    if (store.syncState != 'sync') {
      for (final x in l) {
        if (x.index > (prev[x.id] ?? 99) &&
            vus.add('${x.id} ${x.index} ${ymd(x.serie.debut!)}')) {
          timer?.cancel();
          timer = Timer(const Duration(milliseconds: 2150), () => _fire(x));
          break; // la plus longue d'abord
        }
      }
    }
    prev = {for (final x in l) x.id: x.index};
  }

  void _fire(Objectif x) {
    if (!mounted) return;
    setState(() => o = x);
    HapticFeedback.heavyImpact();
    c.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    prev = {for (final x in objectifs()) x.id: x.index};
    store.addListener(_watch);
  }

  @override
  void dispose() {
    store.removeListener(_watch);
    timer?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: c,
          builder: (context, _) {
            final r = o?.rang;
            if (!c.isAnimating || r == null) return const SizedBox.expand();
            final t = c.value;
            final calme = MediaQuery.disableAnimationsOf(context);
            final fade = (t < .1 ? t / .1 : (t > .86 ? (1 - t) / .14 : 1.0)).clamp(0.0, 1.0);
            final pop = calme ? 1.0 : Curves.easeOutBack.transform((t / .22).clamp(0.0, 1.0));
            const gold = [Shadow(offset: Offset(0, 2), blurRadius: 6, color: Color(0x99000000))];
            return Opacity(
              opacity: fade,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: .62),
                child: CustomPaint(
                  painter: _Eclat(calme ? .5 : t, r, o!.index),
                  child: Center(
                    child: Transform.scale(
                      scale: pop,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _Rond(r, 128),
                        const SizedBox(height: 20),
                        Text(dureeSerie(o!.jours),
                            style: const TextStyle(
                                fontSize: 44, fontWeight: FontWeight.w900, color: Colors.white, shadows: gold)),
                        Text('Rang ${r.nom}',
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFFACC15),
                                shadows: gold)),
                        const SizedBox(height: 8),
                        Text(o!.nom,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white, shadows: gold)),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

/// Les rayons derrière la médaille, puis les éclats qui partent : de plus en plus nombreux.
class _Eclat extends CustomPainter {
  final double t;
  final Rang r;
  final int index;
  _Eclat(this.t, this.r, this.index);

  @override
  void paint(Canvas canvas, Size s) {
    // Le centre de la médaille, un peu au-dessus du milieu : le texte est dessous.
    final m = Offset(s.width / 2, s.height / 2 - 72);
    if (index >= 2) {
      final n = 8 + 2 * index, len = 130.0 + 26 * index;
      final ray = Paint()
        ..shader = RadialGradient(colors: [r.a.withValues(alpha: .7), r.a.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: m, radius: len));
      for (var i = 0; i < n; i++) {
        final a = 2 * pi * i / n + t * 1.1, w = pi / n * .55;
        canvas.drawPath(
            Path()
              ..moveTo(m.dx, m.dy)
              ..lineTo(m.dx + cos(a - w) * len, m.dy + sin(a - w) * len)
              ..lineTo(m.dx + cos(a + w) * len, m.dy + sin(a + w) * len)
              ..close(),
            ray);
      }
    }
    final u = ((t - .1) / .6).clamp(0.0, 1.0);
    if (u <= 0 || u >= 1) return;
    final alea = Random(index), n = 14 + 10 * index, far = 130.0 + 24 * index;
    for (var i = 0; i < n; i++) {
      final a = 2 * pi * (i + alea.nextDouble()) / n;
      final d = 60 + (far * (.5 + alea.nextDouble() * .7)) * Curves.easeOutCubic.transform(u);
      final paint = Paint()
        ..color = (i.isEven ? const Color(0xFFFACC15) : Color.lerp(r.a, Colors.white, .35)!)
            .withValues(alpha: 1 - u * u);
      canvas.drawCircle(m + Offset(cos(a) * d, sin(a) * d + 60 * u * u), 2.5 + alea.nextDouble() * 3.5, paint);
    }
  }

  @override
  bool shouldRepaint(_Eclat o) => o.t != t;
}
