// Les huit heures : la barre de la journée (le travail fait, à faire, et ce qui manque), le bouton qui la
// décale, et la feuille où une tâche prend son heure. Même chose au bureau (bureau/src/lib/Huit.svelte).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avenir.dart' show shortDay;
import 'blocs.dart';
import 'corbeille.dart';
import 'echanger.dart';
import 'evenement.dart';
import 'heures.dart';
import 'models.dart';
import 'store.dart';
import 'tout.dart';
import 'ui.dart';
import 'widget.dart' show sansEmoji;

const vertFait = Color(0xFF22C55E);
const _ambre = Color(0xFFF59E0B);

/// Une heure qui peut passer minuit : « 25 h » se lit « 1 h ».
String heureDite(int m) => hm(m % 1440);

/// Où en est une journée : son travail, ce qui manque aux huit heures, et la couleur qui le dit.
class Compte {
  final int travail, manque;
  final int? fin;
  Compte(List<Ligne> l)
      : travail = minutesDeTravail(l),
        manque = max(0, journeePleine - minutesDeTravail(l)),
        fin = finDuTravail(l);
  bool get plein => manque == 0;
  Color get couleur => plein ? vertFait : (manque <= 120 ? _ambre : prioColors[0]);
  IconData get icone => plein ? Icons.check_circle_rounded : Icons.warning_rounded;
  String get dit => travail == 0 ? 'Aucun travail prévu' : '${dur(travail)} de travail';
  String get suite => [
        if (!plein) 'Il manque ${dur(manque)}',
        if (fin != null) '${plein ? 'Fin' : 'fin'} à ${heureDite(fin!)}',
      ].join(' · ');
}

/// La journée d'un trait, sous son compte : ce qui est fait, ce qui reste à faire, le repos en gris, et en
/// pointillés les heures qui manquent, là où il y a encore de la place. Un appui dit ce qui compte.
class BarreJour extends StatelessWidget {
  final List<Ligne> lignes;
  final DateTime jour;
  final Widget? action; // « Décaler », au bout
  final bool detail; // un appui ouvre le détail
  const BarreJour(this.lignes, this.jour, {this.action, this.detail = true, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = Compte(lignes), n = DateTime.now();
    final placees = [for (final x in lignes) if (x.placee && x.duree > 0) x];
    final auj = ymd(n) == ymd(jour), m = n.hour * 60 + n.minute;
    final debut = placees.fold(8 * 60, (a, x) => min(a, x.debut!)) ~/ 60 * 60;
    final manques = _trous(placees, c.manque, auj ? max(m, debut) : debut);
    final fin = min(
        24 * 60,
        ([18 * 60, for (final x in placees) x.fin, for (final x in manques) x.$2].reduce(max) + 59) ~/ 60 * 60);
    return Semantics(
      button: detail,
      label: '${c.dit}. ${c.suite}',
      child: InkWell(
        onTap: detail ? () => sheet<void>(context, HuitSheet(jour)) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(c.icone, size: 24, color: c.couleur),
              const SizedBox(width: 9),
              Expanded(
                child: ExcludeSemantics(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.dit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
                    if (c.suite.isNotEmpty)
                      Text(c.suite,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w600, color: p.sub)),
                  ]),
                ),
              ),
              ?action,
            ]),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: SizedBox(
                height: 12,
                child: CustomPaint(
                    painter: _Trait(
                        debut: debut,
                        fin: fin,
                        repos: [for (final x in placees) if (!x.travail && !x.libre) (x.debut!, x.fin)],
                        travail: travailDe(lignes),
                        manques: manques,
                        maintenant: auj && m >= debut && m <= fin ? m : null,
                        faire: p.accent,
                        manque: c.couleur,
                        gris: p.sub.withValues(alpha: .45),
                        fond: p.line,
                        encre: p.ink)),
              ),
            ),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(children: [
                for (final (i, h) in [debut, fin].indexed) ...[
                  if (i > 0) const Spacer(),
                  Text(heureDite(h), style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, color: p.sub)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Les premiers trous de la journée où loger ce qui manque ; le temps libre en est un.
List<(int, int)> _trous(List<Ligne> l, int manque, int depuis) {
  final pris = [for (final x in l) if (!x.libre) (x.debut!, x.fin)]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <(int, int)>[];
  var t = depuis, reste = manque;
  for (final (a, b) in [...pris, (24 * 60, 24 * 60)]) {
    if (reste <= 0) break;
    if (a > t) {
      final n = min(reste, a - t);
      out.add((t, t + n));
      reste -= n;
    }
    t = max(t, b);
  }
  return out;
}

class _Trait extends CustomPainter {
  final int debut, fin;
  final List<(int, int)> repos, manques;
  final List<(int, int, bool)> travail;
  final int? maintenant;
  final Color faire, manque, gris, fond, encre;
  _Trait(
      {required this.debut,
      required this.fin,
      required this.repos,
      required this.travail,
      required this.manques,
      required this.maintenant,
      required this.faire,
      required this.manque,
      required this.gris,
      required this.fond,
      required this.encre});

  @override
  void paint(Canvas canvas, Size size) {
    double x(int m) => (m - debut) / (fin - debut) * size.width;
    // Un filet entre deux morceaux qui se touchent.
    RRect bout(int a, int b, [double creux = 0]) => RRect.fromRectAndRadius(
        Rect.fromLTRB(x(a) + 1 + creux, creux, max(x(a) + 2, x(b) - 1 - creux), size.height - creux),
        const Radius.circular(4));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, size.height / 2 - 1.5, size.width, 3), const Radius.circular(2)),
        Paint()..color = fond);
    for (final (a, b) in repos) {
      canvas.drawRRect(bout(a, min(b, fin)), Paint()..color = gris);
    }
    for (final (a, b) in manques) {
      final r = bout(a, min(b, fin), .8);
      canvas.drawRRect(r, Paint()..color = manque.withValues(alpha: .16));
      final bord = Path()..addRRect(r);
      final trait = Paint()
        ..color = manque
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      for (final m in bord.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 7) {
          canvas.drawPath(m.extractPath(d, d + 4), trait);
        }
      }
    }
    for (final (a, b, fait) in travail) {
      canvas.drawRRect(bout(a, min(b, fin)), Paint()..color = fait ? vertFait : faire);
    }
    if (maintenant != null) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x(maintenant!), size.height / 2), width: 3, height: size.height + 6),
              const Radius.circular(2)),
          Paint()..color = encre);
    }
  }

  @override
  bool shouldRepaint(_Trait o) => true;
}

/// Ce qui compte dans les huit heures, et combien : un appui sur une ligne la règle.
class HuitSheet extends StatelessWidget {
  final DateTime jour;
  const HuitSheet(this.jour, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        final l = store.journee(jour), c = Compte(l);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(c.icone, size: 28, color: c.couleur),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${c.travail == 0 ? '0 h' : dur(c.travail)} / ${dur(journeePleine)}',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.ink)),
            ),
            IconButton(tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 4),
          for (final x in l)
            if (x.sorte != Sorte.repere && x.sorte != Sorte.rappel && x.debut != -1)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => reglerLigne(context, x, jour),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    TypeDot(x.sujet, size: 30),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(x.nom,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink)),
                    ),
                    if (x.debut == null)
                      Text('À placer', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _ambre))
                    else
                      Text(dur(x.duree),
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: x.travail ? p.ink : p.sub)),
                    const SizedBox(width: 10),
                    Icon(x.travail ? Icons.work_rounded : Icons.self_improvement_rounded,
                        semanticLabel: x.travail ? 'Compte' : 'Ne compte pas',
                        size: 20,
                        color: x.travail ? (x.faite ? vertFait : p.accent) : p.sub),
                  ]),
                ),
              ),
        ]);
      });
}

/// Ouvre ce qui règle une ligne : l'heure d'une tâche ou d'une date, sinon sa propre fiche.
Future<void> reglerLigne(BuildContext context, Ligne x, DateTime jour) async {
  switch (x.sorte) {
    case Sorte.google:
      openGoogle(context, x.fiche!);
    case Sorte.bloc || Sorte.repere:
      openBlock(context, x.bloc!.block, occ: x.bloc);
    case Sorte.tache || Sorte.date || Sorte.rappel:
      await reglerHeure(context, x, jour);
  }
}

// ---- L'heure ----

/// Les demi-heures de la journée, toutes sous les yeux : trois heures par rangée, de 6 h à 23 h 30, et un point sous
/// celles qui sont déjà prises. `plie` : là où l'heure n'est qu'un détail, elle tient sur une ligne qui s'ouvre d'un
/// appui. Même grille que Heures.svelte.
class HeureGrille extends StatefulWidget {
  final int value;
  final Set<int> prises;
  final bool plie;
  final ValueChanged<int> onChanged;
  const HeureGrille(this.value, this.onChanged, {this.prises = const {}, this.plie = false, super.key});
  @override
  State<HeureGrille> createState() => _HeureGrilleState();
}

class _HeureGrilleState extends State<HeureGrille> {
  static const _debut = 6 * 60, _parRang = 6;
  late bool ouvert = !widget.plie;
  // Posée au quart d'heure, ou avant 6 h : elle a sa place à elle en tête, et la garde si on en essaie une autre.
  late final int? dehors = widget.value < _debut || widget.value % 30 != 0 ? widget.value : null;

  void choisir(int h) {
    HapticFeedback.selectionClick();
    if (widget.plie) setState(() => ouvert = false);
    widget.onChanged(h);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final rangs = [
      if (dehors != null) [dehors!],
      for (var h = _debut; h < 24 * 60; h += 30 * _parRang) [for (var i = 0; i < _parRang; i++) h + 30 * i],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.plie) _ligne(p),
      if (ouvert)
        for (final (i, rang) in rangs.indexed)
          Padding(
            padding: EdgeInsets.only(top: i > 0 || widget.plie ? 6 : 0),
            child: Row(spacing: 5, children: [
              for (var k = 0; k < _parRang; k++)
                Expanded(child: k < rang.length ? _case(p, rang[k]) : const SizedBox()),
            ]),
          ),
    ]);
  }

  Widget _ligne(Pal p) => Semantics(
        button: true,
        expanded: ouvert,
        label: 'À ${hm(widget.value)}. Changer l\'heure',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            // Le clavier laisse la place aux heures.
            FocusScope.of(context).unfocus();
            setState(() => ouvert = !ouvert);
          },
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
                border: Border.all(color: p.line, width: 1.5), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.schedule_rounded, size: 21, color: p.accent),
              const SizedBox(width: 9),
              Expanded(
                child: Text('À ${hm(widget.value)}',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, color: p.ink)),
              ),
              Icon(ouvert ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: p.sub),
            ]),
          ),
        ),
      );

  Widget _case(Pal p, int h) {
    final on = h == widget.value, pleine = h % 60 == 0, prise = widget.prises.contains(h ~/ 30 * 30);
    return Semantics(
      button: true,
      selected: on,
      label: '${hm(h)}${prise ? ', déjà pris' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => choisir(h),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
              color: on ? p.accent : null,
              border: Border.all(color: on ? p.accent : p.line, width: 1.5),
              borderRadius: BorderRadius.circular(12)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(hm(h),
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: pleine ? 15.5 : 13,
                      height: 1.2,
                      fontWeight: pleine ? FontWeight.w900 : FontWeight.w700,
                      color: on ? p.onAccent : (pleine ? p.ink : p.sub))),
            ),
            const SizedBox(height: 3),
            Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: prise ? (on ? p.onAccent : _ambre) : Colors.transparent)),
          ]),
        ),
      ),
    );
  }
}

/// Les demi-heures où quelque chose est déjà prévu.
Set<int> heuresPrises(List<Ligne> l, {String sauf = ''}) => {
      for (var h = 0; h < 24 * 60; h += 30)
        if (l.any((x) =>
            x.cle != sauf && x.placee && !x.faite && !x.libre && x.duree > 0 && x.debut! < h + 30 && x.fin > h))
          h
    };

typedef Reglage = ({int heure, int duree, bool travail, bool toujours});

/// À quelle heure, combien de temps, et si ça compte dans les huit heures. `pose` : la ligne n'est pas encore dans
/// ce jour, elle n'a pas à en partir.
class HeureSheet extends StatefulWidget {
  final Ligne ligne;
  final DateTime jour;
  final bool pose;
  final int? heure; // l'heure libre qu'il a touchée
  const HeureSheet(this.ligne, this.jour, {this.pose = false, this.heure, super.key});
  @override
  State<HeureSheet> createState() => _HeureSheetState();
}

class _HeureSheetState extends State<HeureSheet> {
  late final jour = store.journee(widget.jour);
  Ligne get x => widget.ligne;
  late int heure = widget.heure ?? switch (x.tache) {
    null when widget.pose => heureAilleurs(jour, x, widget.jour),
    _ when x.placee => x.debut!,
    null => heureLibre(jour, widget.jour),
    final t => heureProposee(jour, store.journee(), t, widget.jour),
  };
  late int duree = x.duree;
  late bool travail = x.travail;
  // Sans heure à elle, ce qu'il choisit devient son habitude.
  late bool toujours = x.tache?.repeats == true && x.debut == null;
  bool get rappel => x.sorte == Sorte.rappel;
  late final departs = widget.pose ? const <Depart>[] : departsLigne(x, widget.jour);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget titre(String s) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub)));
    final auj = ymd(widget.jour) == ymd(DateTime.now());
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        TypeDot(x.sujet, size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
            Text(auj ? 'Aujourd\'hui' : longDate(widget.jour), style: TextStyle(fontSize: 13.5, color: p.sub)),
          ]),
        ),
        if (!widget.pose) BoutonEchanger(x, widget.jour),
        if (departs.isNotEmpty) Corbeille(departs, avant: () => Navigator.pop(context)),
        IconButton(tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      // Le nom et le bouton restent là ; sur un petit écran, le reste défile entre les deux.
      Flexible(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            titre('À quelle heure'),
            HeureGrille(heure, (h) => setState(() => heure = h), prises: heuresPrises(jour, sauf: x.cle)),
            if (!rappel) ...[
              titre('Combien de temps'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final d in {30, 60, 90, 120, 180, x.duree}.where((d) => d > 0).toList()..sort())
                  Pick(dur(d), duree == d, () => setState(() => duree = d), side: 12),
              ]),
              // Un bloc fixe le dit par son nom : rien à retenir pour lui.
              if (x.sorte != Sorte.bloc) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: travail,
                  onChanged: (v) => setState(() => travail = v),
                  title: Text('Compte dans les ${dur(journeePleine)} de travail',
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
                ),
              ],
            ],
            if (x.tache?.repeats == true) ...[
              const SizedBox(height: 6),
              Segmented({'jour': auj ? 'Aujourd\'hui' : shortDay(widget.jour), 'toujours': 'Chaque fois'},
                  toujours ? 'toujours' : 'jour', (v) => setState(() => toujours = v == 'toujours'),
                  expand: true),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
          onPressed: () => Navigator.pop<Reglage>(
              context, (heure: heure, duree: duree, travail: travail, toujours: toujours)),
          child: Text('Mettre à ${hm(poser(jour, x, heure, duree: duree).heure)}')),
    ]);
  }
}

/// Règle l'heure d'une ligne. Dit ce qui a changé, avec de quoi revenir en arrière.
Future<void> reglerHeure(BuildContext context, Ligne x, DateTime jour, {int? heure}) async {
  HapticFeedback.selectionClick();
  final says = ScaffoldMessenger.of(context);
  final r = await sheet<Reglage>(context, HeureSheet(x, jour, heure: heure), fixe: true);
  if (r == null) return;
  VoidCallback? retour;
  if (r.duree != x.duree || r.travail != x.travail) {
    if (x.tache != null) retour = store.reglerDuree(x.tache!, r.duree, r.travail, jour);
    if (x.sorte == Sorte.date) retour = store.reglerDate(x.fiche!, duree: r.duree, travail: r.travail);
  }
  final m = store.mettre(x, jour, r.heure, toujours: r.toujours);
  if (m == null) return;
  sayUndo(says, ditMise(m, x.nom, toujours: r.toujours && m.heure == r.heure), () {
    m.undo();
    retour?.call();
  });
}

/// « 14 h : Défi social · Ben à 15 h 15 » : où va la ligne, et ce qu'elle a poussé. `quand` : son jour.
String ditMise(Mise m, String nom, {String quand = '', bool toujours = false}) {
  final suite = switch (m.suite) {
    [] => '',
    [final y] => ' · ${sansPoint(sansEmoji(y.$1))} à ${hm(y.$2)}',
    _ => ' · la suite se décale',
  };
  return '$quand${hm(m.heure)}${toujours ? ', chaque fois' : ''} : ${suite.isEmpty ? nom : sansPoint(sansEmoji(nom))}$suite';
}

/// Pose une tâche simple un jour, à l'heure qu'il choisit ; null s'il a refermé sans choisir.
Future<Mise?> poserAvecHeure(BuildContext context, Task t, DateTime jour, {int? heure}) async {
  final r = await sheet<Reglage>(context, HeureSheet(aPlacer(t, jour), jour, pose: true, heure: heure), fixe: true);
  if (r == null) return null;
  final (jourAvant, heureAvant) = (t.pickedOn, t.heures[t.pickedOn]);
  final retour = r.duree != (t.duree ?? (t.call ? 30 : 60)) || r.travail != t.travail
      ? store.reglerDuree(t, r.duree, r.travail, jour)
      : null;
  store.poserLe(t, jour, heure: r.heure);
  final m = store.mettre(aPlacer(t, jour), jour, r.heure);
  return (
    heure: m?.heure ?? r.heure,
    suite: m?.suite ?? const [],
    undo: () {
      m?.undo();
      store.poserLe(t, jourAvant == null ? null : dateOf(jourAvant), heure: heureAvant);
      retour?.call();
    }
  );
}

// ---- Décaler ----

/// Levé plus tard : « je commence à 11 h », et le reste de la journée suit.
class DecalerSheet extends StatefulWidget {
  final DateTime jour;
  const DecalerSheet(this.jour, {super.key});
  @override
  State<DecalerSheet> createState() => _DecalerSheetState();
}

class _DecalerSheetState extends State<DecalerSheet> {
  late final avant = store.journee(widget.jour);
  late final premiere = premiereDe(avant)!;
  late int heure = () {
    final n = DateTime.now(), m = n.hour * 60 + n.minute;
    final suite = (m + 29) ~/ 30 * 30;
    return ymd(n) == ymd(widget.jour) && suite > premiere.debut! ? min(suite, 23 * 60 + 30) : premiere.debut!;
  }();

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final apres = avecHeures(avant, decaler(avant, heure));
    final change = heure != premiere.debut;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.update_rounded, size: 28, color: p.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Je commence à ${hm(heure)}',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: p.ink)),
        ),
        IconButton(tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 12),
        child: Text('Prévu à ${hm(premiere.debut!)} : ${sansPoint(premiere.nom)}. Le reste suit.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, color: p.sub)),
      ),
      HeureGrille(heure, (h) => setState(() => heure = h)),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(border: Border.all(color: p.line), borderRadius: BorderRadius.circular(14)),
        child: BarreJour(apres, widget.jour, detail: false),
      ),
      const SizedBox(height: 14),
      FilledButton(
          onPressed: change ? () => Navigator.pop(context, heure) : null,
          child: Text(change ? 'Décaler la journée' : 'Choisis une autre heure')),
    ]);
  }
}

/// Un nom court, sans ce qui suit le point.
String sansPoint(String nom) => nom.split(' · ').first.trim();

Future<void> decalerJournee(BuildContext context, DateTime jour) async {
  HapticFeedback.selectionClick();
  final says = ScaffoldMessenger.of(context);
  final h = await sheet<int>(context, DecalerSheet(jour));
  if (h == null) return;
  HapticFeedback.mediumImpact();
  final undo = store.decalerA(jour, h);
  final fin = finDuTravail(store.journee(jour));
  sayUndo(says, 'Début à ${hm(h)}${fin == null ? '' : ' · fin à ${heureDite(fin)}'}', undo);
}
