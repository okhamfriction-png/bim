// Today : la journée, heure par heure. Les tâches et l'agenda ne font qu'une liste : chaque ligne a son
// heure et se coche. Un appui long prend une ligne et la pose à une autre heure ; un appui sur son heure
// ouvre le choix précis. En tête, ce qui n'a pas encore d'heure, et le compte des huit heures de travail.
// Même liste au bureau (bureau/src/lib/Journee.svelte).
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ajout.dart';
import 'evenement.dart';
import 'google.dart';
import 'heures.dart';
import 'horloge.dart';
import 'huit.dart';
import 'icones.dart';
import 'idees.dart';
import 'models.dart';
import 'prevoir.dart';
import 'rappels.dart';
import 'store.dart';
import 'tout.dart';
import 'types.dart';
import 'ui.dart';

const _ambre = Color(0xFFF59E0B);

/// Les heures libres se montrent jusqu'à celle-là.
const _dernierLibre = 21;

class Journee extends StatefulWidget {
  const Journee({super.key});
  @override
  State<Journee> createState() => _JourneeState();
}

class _JourneeState extends State<Journee> with ChaqueMinute {
  // Chaque rang (une ligne, une heure libre) et l'heure où il commence, dans l'ordre de l'écran.
  final cles = <String, GlobalKey>{};
  List<(String, int)> rangs = const [];

  // La ligne tenue du doigt ; l'heure qu'il vise, et celle qu'elle y prendrait (heures.dart, `poser`).
  Ligne? prise;
  int? cible, prend;
  bool bouge = false;
  double depart = 0, ecart = 0; // là où il l'a prise ; du doigt au haut de la ligne
  double doigt = 0;
  OverlayEntry? ombre;
  Timer? defile;

  /// Le créneau en cours avance avec l'heure, sauf pendant qu'on tient une ligne.
  @override
  void minutePassee() {
    if (prise == null) super.minutePassee();
  }

  @override
  void dispose() {
    defile?.cancel();
    ombre?.remove();
    super.dispose();
  }

  GlobalKey cle(String k) => cles[k] ??= GlobalKey();
  RenderBox? boite(String k) {
    final o = cles[k]?.currentContext?.findRenderObject();
    return o is RenderBox && o.hasSize ? o : null;
  }

  // ---- Déplacer une ligne ----

  /// L'heure sous une hauteur d'écran. Un rang qui couvre plusieurs heures se partage entre elles.
  int? heureA(double y) {
    int? derniere;
    for (final (i, (k, debut)) in rangs.indexed) {
      final b = boite(k);
      if (b == null) continue;
      final suite = rangs.skip(i + 1).where((r) => r.$2 > debut).firstOrNull?.$2;
      final fin = suite ?? max(debut + 60, (_dernierLibre + 1) * 60);
      final heures = [
        if (debut % 60 != 0) debut,
        for (var h = (debut + 59) ~/ 60 * 60; h < fin; h += 60) h,
      ];
      if (heures.isEmpty) heures.add(debut);
      final haut = b.localToGlobal(Offset.zero).dy;
      if (y < haut + b.size.height) {
        final part = ((y - haut) / b.size.height).clamp(0.0, .999);
        return min(heures[(part * heures.length).floor()], 23 * 60);
      }
      derniere = heures.last;
    }
    return derniere == null ? null : min(derniere, 23 * 60);
  }

  void prendre(Ligne x, LongPressStartDetails d) {
    if (x.sorte == Sorte.google || x.sorte == Sorte.repere || (x.debut ?? 0) < 0) {
      // Son heure vient d'ailleurs : sa fiche la change.
      HapticFeedback.selectionClick();
      x.sorte == Sorte.rappel
          ? openReminder(context, event: x.fiche)
          : reglerLigne(context, x, DateTime.now());
      return;
    }
    final b = boite(x.cle);
    if (b == null) return;
    HapticFeedback.mediumImpact();
    doigt = depart = d.globalPosition.dy;
    ecart = doigt - b.localToGlobal(Offset.zero).dy;
    setState(() {
      prise = x;
      cible = prend = x.debut;
      bouge = false;
    });
    final cote = b.localToGlobal(Offset.zero).dx, large = b.size.width;
    ombre = OverlayEntry(builder: (_) => _Ombre(x, prend, top: doigt - ecart, left: cote, width: large));
    Overlay.of(context).insert(ombre!);
    defile = Timer.periodic(const Duration(milliseconds: 16), (_) => _defiler());
  }

  void bouger(LongPressMoveUpdateDetails d) {
    if (prise == null) return;
    doigt = d.globalPosition.dy;
    _viser();
  }

  void _viser() {
    // Tenue sans bouger, elle garde son heure.
    if ((doigt - depart).abs() < 8 && !bouge) return;
    bouge = true;
    final h = heureA(doigt);
    if (h != cible && h != null) {
      HapticFeedback.selectionClick();
      setState(() => cible = h);
      prend = poser(store.journee(), prise!, h).heure;
    }
    ombre?.markNeedsBuild();
  }

  /// Près d'un bord, la liste défile sous le doigt.
  void _defiler() {
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos == null || prise == null) return;
    final vue = MediaQuery.sizeOf(context).height;
    final haut = doigt < 130 ? doigt - 130 : 0.0, bas = doigt > vue - 150 ? doigt - (vue - 150) : 0.0;
    final pas = (haut + bas) / 9;
    if (pas == 0) return;
    final a = (pos.pixels + pas).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (a == pos.pixels) return;
    pos.jumpTo(a);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && prise != null) _viser();
    });
  }

  void lacher({bool garder = true}) {
    defile?.cancel();
    ombre?.remove();
    ombre = null;
    final x = prise, h = cible;
    if (x == null) return;
    setState(() => prise = cible = null);
    if (!garder || h == null || !bouge) return;
    HapticFeedback.mediumImpact();
    final toujours = x.tache?.repeats == true && x.debut == null || '${x.fiche?['repeat'] ?? ''}'.isNotEmpty;
    final m = store.mettre(x, DateTime.now(), h);
    if (m != null) {
      sayUndo(ScaffoldMessenger.of(context), ditMise(m, x.nom, toujours: toujours && m.heure == h), m.undo);
    }
  }

  // ---- L'écran ----

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, agendas]),
      builder: (context, _) {
        final p = Pal.of(context);
        final now = DateTime.now(), m = now.hour * 60 + now.minute;
        const fold = 'plie-today';
        final open = !store.openSections.contains(fold);
        final jour = store.journee(now);
        final entieres = [for (final x in jour) if (x.entiere && !x.faite) x];
        final toutes = [for (final x in jour) if (!x.entiere) x];
        // Ce qui est coché s'en va : on le retrouve dans l'historique.
        final reste = [for (final x in toutes) if (!x.faite) x];
        final placees = [for (final x in reste) if (x.placee) x];
        final libres = prise == null ? const <int>[] : _libres(toutes, now.hour);
        final suite = <(int, Ligne?)>[
          for (final x in placees) (x.debut!, x),
          for (final h in libres) (h * 60, null),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        rangs = [for (final (h, x) in suite) (x?.cle ?? 'libre-$h', h)];
        final enCours = placees.where((x) => _court(x, m)).toSet();
        final premiere = premiereDe(toutes);
        // Le premier travail aurait dû commencer : le bouton se remplit.
        final tard = premiere != null && premiere.debut! + 15 < m && !toutes.any((x) => x.faite && x.travail);
        final trait = enCours.isEmpty ? suite.indexWhere((r) => r.$1 > m) : -1;

        final liste = Panel(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          header: Semantics(
            button: true,
            label: 'Today, ${open ? 'refermer' : 'ouvrir'}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                store.toggleSection(fold);
              },
              child: PanelHead('Today',
                  icon: Icons.wb_sunny_rounded,
                  color: p.accent,
                  count: '${cap(dayNames[now.weekday - 1].substring(0, 3))}. ${now.day}',
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Idées',
                      icon: const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217)),
                      onPressed: () => sheet(context, const CarnetIdees(), fixe: true),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    ),
                    // Tout ce qui a quitté la liste, jour par jour.
                    IconButton(
                      onPressed: () => openHistory(context),
                      tooltip: 'Historique',
                      icon: Icon(Icons.history_rounded, size: 21, color: p.sub),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                    ),
                    Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 24, color: p.sub),
                    AddPlus('Nouvelle tâche du jour', p.accent,
                        () => sheet<void>(context, const AddTaskSheet(into: 'today'))),
                  ])),
            ),
          ),
          children: [
            BarreJour(toutes, now,
                action: premiere == null
                    ? null
                    : _BoutonDecaler(plein: tard, onTap: () => decalerJournee(context, now))),
            // Un changement que Google a refusé : dit une fois, il le ferme quand il l'a lu.
            for (final (id, r) in agendas.refusals) RefusalLine(id, r),
            if (open) ...[
              for (final x in reste)
                if (!x.placee) _ligne(p, x, false, m),
              for (final (i, (h, x)) in suite.indexed) ...[
                if (i == trait) const _Maintenant(),
                if (x == null)
                  _Libre(h,
                      key: cle('libre-$h'),
                      visee: prise != null && _vise('libre-$h', h),
                      onTap: () => sheet<void>(context, AddTaskSheet(into: 'today', heure: h)))
                else
                  _ligne(p, x, enCours.contains(x), m),
              ],
              if (reste.isEmpty && libres.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(toutes.isEmpty ? 'Rien de prévu aujourd\'hui.' : 'Tout est fait pour aujourd\'hui.',
                      style: TextStyle(fontSize: 14.5, height: 1.4, color: p.sub)),
                ),
            ],
          ],
        );
        if (entieres.isEmpty) return liste;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Wrap(spacing: 6, runSpacing: 6, children: [for (final x in entieres) JourEntier(x)]),
          ),
          liste,
        ]);
      });

  static bool _court(Ligne x, int m) => x.duree > 0 && x.debut! <= m && m < x.fin;

  /// Les heures où il n'y a rien, d'ici à ce soir : de quoi voir où poser une tâche.
  static List<int> _libres(List<Ligne> l, int maintenant) => [
        for (var h = max(maintenant, 7); h <= _dernierLibre; h++)
          if (!l.any((x) =>
              x.placee &&
              !(x.faite && x.debut! >= h * 60) &&
              (x.debut! ~/ 60 == h || (x.debut! < (h + 1) * 60 && x.fin > h * 60))))
            h
      ];

  /// Le rang visé : le dernier qui commence avant l'heure visée.
  bool _vise(String k, int debut) {
    if (cible == null) return false;
    return rangs.where((r) => r.$2 <= cible!).lastOrNull?.$1 == k;
  }

  Widget _ligne(Pal p, Ligne x, bool enCours, int m) {
    final c = lookColor(x.sujet);
    final tenue = prise?.cle == x.cle;
    final visee = prise != null && !tenue && x.placee && _vise(x.cle, x.debut!);
    final passe = x.placee && x.fin <= m && x.debut! < m;
    void regler() => reglerLigne(context, x, DateTime.now());
    final tirer = etirable(x);
    final cadran = _Heure(x, enCours: enCours, passe: passe, haut: tirer ? 30 : 44, onTap: regler);
    final heure = tirer ? Column(mainAxisSize: MainAxisSize.min, children: [cadran, _Poignee(x, onTap: regler)]) : cadran;
    final apres = AutreJour(x);
    return GestureDetector(
      key: cle(x.cle),
      onLongPressStart: (d) => prendre(x, d),
      onLongPressMoveUpdate: bouger,
      onLongPressEnd: (_) => lacher(),
      onLongPressCancel: () => lacher(garder: false),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: tenue ? .3 : 1,
        child: Container(
          decoration: BoxDecoration(
              color: visee
                  ? p.accent.withValues(alpha: .28)
                  : enCours
                      ? c.withValues(alpha: .12)
                      : null,
          ),
          foregroundDecoration: enCours
              ? BoxDecoration(border: Border(left: BorderSide(color: c, width: 3)))
              : null,
          child: x.tache != null
              ? TaskLine(x.tache!, key: ValueKey(x.tache!.id), avant: heure, duree: x.placee ? x.duree : 0, apres: apres, onDone: () {})
              : LigneAgenda(x, avant: heure, apres: apres),
        ),
      ),
    );
  }
}

/// Ce qui dure toute la journée (Jour de l'an, congés) : une étiquette au-dessus de Today. Un appui ouvre sa fiche.
class JourEntier extends StatelessWidget {
  final Ligne x;
  const JourEntier(this.x, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final (icone, c) = eventLook('${x.fiche!['t']}', agendas.colorOf('${x.fiche!['a']}'));
    return Material(
      color: Color.alphaBlend(c.withValues(alpha: .13), p.card),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => reglerLigne(context, x, DateTime.now()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, size: 17, color: c),
            const SizedBox(width: 6),
            Flexible(
              child: Text(x.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, height: 1.2, fontWeight: FontWeight.w700, color: p.ink)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// L'heure d'une ligne, et celle où elle finit. Sans heure : de quoi la choisir.
class _Heure extends StatelessWidget {
  final Ligne x;
  final bool enCours, passe;
  final double haut; // plus bas quand la poignée de la durée vient dessous
  final VoidCallback onTap;
  const _Heure(this.x, {required this.enCours, required this.passe, required this.haut, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final petit = TextStyle(fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w800, color: p.sub);
    return Semantics(
      button: true,
      label: x.placee ? '${hm(x.debut!)}, changer l\'heure' : 'Choisir l\'heure',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: x.debut == -2 ? () => openReminder(context, event: x.fiche) : onTap,
        child: SizedBox(
          width: 60,
          height: haut,
          child: Padding(
            padding: EdgeInsets.fromLTRB(3, haut == 30 ? 12 : 0, 3, 0),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: switch (x.debut) {
                  null => [const Icon(Icons.more_time_rounded, size: 23, color: _ambre)],
                  -2 => [Text('Retard', maxLines: 1, softWrap: false, style: petit.copyWith(color: prioColors[0]))],
                  final d => [
                      Text(heureChiffres(d),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.2,
                              fontWeight: enCours ? FontWeight.w800 : FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: passe && !enCours ? p.sub : p.ink)),
                    ],
                }),
          ),
        ),
      ),
    );
  }

}

/// Une heure libre : un trait fin. Un appui y met une tâche.
class _Libre extends StatelessWidget {
  final int heure;
  final bool visee;
  final VoidCallback onTap;
  const _Libre(this.heure, {required this.visee, required this.onTap, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(
      button: true,
      label: '${hm(heure)} libre, ajouter une tâche',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: visee ? 40 : 27,
          color: visee ? p.accent.withValues(alpha: .28) : null,
          padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
          child: Row(children: [
            SizedBox(
              width: 40,
              child: Text(heureChiffres(heure), textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.sub.withValues(alpha: .8))),
            ),
            const Spacer(),
            Icon(Icons.add_rounded, size: 17, color: p.sub.withValues(alpha: .6)),
          ]),
        ),
      ),
    );
  }
}

/// Maintenant, entre deux lignes.
class _Maintenant extends StatelessWidget {
  const _Maintenant();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 8,
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(left: 4),
              decoration: const BoxDecoration(color: Color(0xFF2563EB), shape: BoxShape.circle)),
          Expanded(child: Container(height: 2, color: const Color(0xFF2563EB))),
        ]),
      );
}

class _BoutonDecaler extends StatelessWidget {
  final bool plein;
  final VoidCallback onTap;
  const _BoutonDecaler({required this.plein, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final forme = ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        side: WidgetStatePropertyAll(BorderSide(color: plein ? p.accent : p.line, width: 1.5)),
        backgroundColor: WidgetStatePropertyAll(plein ? p.accent : null),
        foregroundColor: WidgetStatePropertyAll(plein ? p.onAccent : p.ink));
    return OutlinedButton.icon(
        style: forme,
        onPressed: onTap,
        icon: const Icon(Icons.update_rounded, size: 19),
        label: const Text('Décaler', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)));
  }
}

/// Une ligne d'agenda, avec l'allure d'une tâche : sa case, son icône, son nom.
class LigneAgenda extends StatelessWidget {
  final Ligne x;
  final Widget avant, apres; // son heure, et son calendrier
  const LigneAgenda(this.x, {required this.avant, required this.apres, super.key});

  void cocher(BuildContext context) {
    HapticFeedback.mediumImpact();
    final says = ScaffoldMessenger.of(context);
    if (x.sorte == Sorte.rappel) {
      final e = Map<String, dynamic>.from(x.fiche!);
      store.toggleReminder(x.fiche!);
      sayUndo(says, 'Fait : ${x.nom}', () => store.remettreRappel(e));
      return;
    }
    sayUndo(says, 'Fait : ${x.nom}', store.cocherLigne(x, DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final rappel = x.sorte == Sorte.rappel;
    final c = rappel ? reminderLook(x.fiche!).$2 : lookColor(x.sujet);
    return InkWell(
      onTap: () => rappel ? openReminder(context, event: x.fiche) : reglerLigne(context, x, DateTime.now()),
      child: Padding(
        padding: margeJour,
        child: Row(children: [
          avant,
          if (x.secoche)
            IconButton(
              onPressed: () => cocher(context),
              icon: Icon(Icons.radio_button_unchecked_rounded, semanticLabel: 'Fait', color: c, size: 25),
              visualDensity: VisualDensity.compact,
            )
          else
            const SizedBox(width: 40),
          if (rappel)
            SizedBox(width: 30, height: 30, child: Icon(reminderLook(x.fiche!).$1, size: 22, color: c))
          else
            TypeDot(x.sujet, size: 30),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NomEtDuree(
                  Text(x.nom,
                      maxLines: rappel ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: p.ink)),
                  x.placee ? x.duree : 0),
              if (x.detail.isNotEmpty)
                Text(x.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, height: 1.3, color: p.sub)),
            ]),
          ),
          if (rappel) CallButton(x.fiche!),
          apres,
        ]),
      ),
    );
  }
}

/// La ligne tenue du doigt : son heure en grand, et son nom.
class _Ombre extends StatelessWidget {
  final Ligne x;
  final int? heure;
  final double top, left, width;
  const _Ombre(this.x, this.heure, {required this.top, required this.left, required this.width});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Positioned(
      top: top,
      left: left,
      width: width,
      child: IgnorePointer(
        child: Material(
          elevation: 10,
          color: p.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.accent, width: 2)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
            child: Row(children: [
              Container(
                constraints: const BoxConstraints(minWidth: 62),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(10)),
                child: Text(heure == null ? '…' : heureChiffres(heure!),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: p.onAccent)),
              ),
              const SizedBox(width: 10),
              TypeDot(x.sujet, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(x.nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sous l'heure, de quoi allonger ou raccourcir la ligne en glissant. Un simple appui ouvre le réglage de l'heure.
class _Poignee extends StatefulWidget {
  final Ligne x;
  final VoidCallback onTap;
  const _Poignee(this.x, {required this.onTap});
  @override
  State<_Poignee> createState() => _PoigneeState();
}

class _PoigneeState extends State<_Poignee> {
  double origine = 0;
  Ligne? prise;
  int? minutes;
  DateTime jour = DateTime.now();

  void appliquer(int n) {
    final x = prise ?? widget.x;
    if (n == x.duree || ymd(jour) != ymd(DateTime.now())) return;
    final undo = store.etirer(x, jour, n);
    final messager = ScaffoldMessenger.of(context);
    if (undo == null) {
      messager.showSnackBar(const SnackBar(content: Text('Durée impossible. Vérifie les rendez-vous et la fin de journée.')));
    } else {
      sayUndo(messager, '${x.nom} · ${dur(n)}', undo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x, n = minutes;
    final couleur = Pal.of(context).accent;
    return Semantics(
      label: 'Durée de ${x.nom}', value: dur(n ?? x.duree),
      increasedValue: dur(x.duree + 15), decreasedValue: dur(max(15, x.duree - 15)),
      onIncrease: () => appliquer(x.duree + 15),
      onDecrease: x.duree > 15 ? () => appliquer(max(15,x.duree - 15)) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: () {},
        onVerticalDragDown: (d) => origine = d.globalPosition.dy,
        onVerticalDragStart: (_) {
          jour = DateTime.now();
          setState(() { prise = x; minutes = x.duree; });
        },
        onVerticalDragUpdate: (d) {
          if (prise == null) return;
          final valeur = max(15, prise!.duree + ((d.globalPosition.dy - origine) / 14).round() * 15);
          if (valeur != minutes) {
            HapticFeedback.selectionClick();
            setState(() => minutes = valeur);
          }
        },
        onVerticalDragEnd: (_) {
          if (minutes != null) appliquer(minutes!);
          setState(() { prise = null; minutes = null; });
        },
        onVerticalDragCancel: () => setState(() { prise = null; minutes = null; }),
        child: SizedBox(width: 60, height: 18, child: Center(child: n == null
            ? Container(width: 19, height: 3, decoration: BoxDecoration(color: Pal.of(context).sub.withValues(alpha: .5), borderRadius: BorderRadius.circular(3)))
            : FittedBox(child: Text(dur(n),style: TextStyle(color: couleur, fontWeight: FontWeight.w800))))),
      ),
    );
  }
}
