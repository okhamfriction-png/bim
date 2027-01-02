// À venir : les jours qui viennent, un par un. On choisit un jour, on voit ce qui revient ce jour-là,
// et on pose un thème sur chaque tâche : « lundi, le micro-trottoir sur ce sujet ». Le « + » ajoute au
// jour choisi une tâche qui n'y vient pas d'habitude, ou une tâche du To do ; la croix en retire une de ce
// jour-là seulement. Le matin venu, tout est dans Today, avec son thème. Même section au bureau (bureau/src/lib/Avenir.svelte).
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ajout.dart';
import 'fiche.dart';
import 'heures.dart';
import 'horloge.dart';
import 'huit.dart';
import 'idees.dart';
import 'models.dart';
import 'prevoir.dart';
import 'screens.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'trame.dart';
import 'ui.dart';
import 'video.dart';

const _violet = violetAvenir;
const _ampoule = Color(0xFFE9A217);

/// Combien de jours on prépare d'avance : de demain à la fin du mois d'après, comme « Prévoir ».
int joursAvenir([DateTime? now]) {
  final n = now ?? DateTime.now(), fin = finAvenir(n);
  return DateTime.utc(fin.year, fin.month, fin.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
}

/// « Lun. 4 janv. »
String shortDay(DateTime d) =>
    '${cap(dayNames[d.weekday - 1].substring(0, 3))}. ${d.day} ${shortMonths[d.month - 1]}';

/// Le thème du jour, sous le nom de la tâche ; rien s'il n'y en a pas.
class ThemeLine extends StatelessWidget {
  final Task task;
  final DateTime day;
  const ThemeLine(this.task, this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final says = task.themeDit(day);
    return says.isEmpty
        ? const SizedBox.shrink()
        : Text(says,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, height: 1.3, color: Pal.of(context).sub));
  }
}

/// Dans une tâche du jour dépliée : son thème, ou de quoi le choisir.
class ThemeButton extends StatelessWidget {
  final Task task;
  final DateTime day;
  const ThemeButton(this.task, this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final says = task.themeDit(day);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => openTheme(context, task, day),
        style: TextButton.styleFrom(
            padding: const EdgeInsets.fromLTRB(4, 4, 10, 4), foregroundColor: p.ink),
        icon: Icon(says.isEmpty ? Icons.lightbulb_outline_rounded : Icons.lightbulb_rounded,
            size: 21, color: _ampoule),
        label: Text(says.isEmpty ? 'Choisir le thème' : says,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

Future<void> openTheme(BuildContext context, Task t, DateTime d) {
  HapticFeedback.selectionClick();
  return sheet<void>(context, ThemeSheet(t, d), fixe: true);
}

/// Met une tâche qui revient un jour donné : son heure et son thème, dans la même fiche. `quitte` : elle quitte
/// Today pour ce jour-là ; à lui de le changer. Null s'il a refermé sans choisir.
Future<Mise?> ouvrirPrevoir(BuildContext context, Task t, DateTime d, {bool quitte = false, int? heure}) {
  HapticFeedback.selectionClick();
  return sheet<Mise>(context, ThemeSheet(t, d, avecHeure: true, quitte: quitte, heure: heure), fixe: true);
}

class Avenir extends StatefulWidget {
  const Avenir({super.key});
  @override
  State<Avenir> createState() => _AvenirState();
}

class _AvenirState extends State<Avenir> {
  DateTime? choisi;

  DateTime demain([int plus = 0]) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + 1 + plus);
  }

  /// Le jour regardé : demain à l'ouverture, et dès que celui qu'on regardait est arrivé.
  DateTime get day => choisi == null || choisi!.isBefore(demain()) ? demain() : choisi!;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = Pal.of(context);
        const fold = 'plie-avenir';
        final open = !store.openSections.contains(fold);
        final lignes = store.journee(day);
        final tasks = [for (final x in lignes) if (x.tache != null) x];
        final kids = store.kidsOn(day);
        return Panel(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          header: Semantics(
            button: true,
            label: 'À venir, ${open ? 'refermer' : 'ouvrir'}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                store.toggleSection(fold);
              },
              child: PanelHead('À venir',
                  icon: Icons.event_note_rounded,
                  color: _violet,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        size: 24, color: p.sub),
                    AddPlus('Ajouter à ce jour', _violet, () {
                      // Refermée, elle s'ouvre : on voit le jour où ça va.
                      if (!open) store.toggleSection(fold);
                      _ajouter(context);
                    }),
                  ])),
            ),
          ),
          children: [
            if (open) ...[
              SizedBox(
                height: 74,
                // À la souris aussi, la ligne se fait glisser : sans ça, un navigateur s'arrête aux premiers jours.
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: joursAvenir(),
                    separatorBuilder: (_, i) =>
                        // Un peu d'air entre deux semaines.
                        SizedBox(width: demain(i).weekday == 7 ? 14 : 5),
                    itemBuilder: (context, i) => _jour(p, demain(i)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                child: Row(children: [
                  Expanded(
                    child: Text(ymd(day) == ymd(demain()) ? 'Demain · ${longDate(day).toLowerCase()}' : longDate(day),
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: p.ink)),
                  ),
                  Tooltip(
                    message: store.schedule.nameOf(store.schedule.weekOf(day)),
                    child: Icon(kids ? Icons.family_restroom_rounded : Icons.self_improvement_rounded,
                        size: 20, color: weekColor(store.schedule.weekOf(day))),
                  ),
                ]),
              ),
              BarreJour(lignes, day),
              for (final x in tasks) _ligne(p, x),
            ],
          ],
        );
      });

  /// Une pastille : le jour, et un point s'il est préparé.
  Widget _jour(Pal p, DateTime d) {
    final on = ymd(d) == ymd(day);
    return Semantics(
      button: true,
      selected: on,
      label: longDate(d),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => choisi = d);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 42,
          decoration: BoxDecoration(
              color: on ? _violet.withValues(alpha: .18) : Colors.transparent,
              border: Border.all(color: on ? _violet : p.line, width: 1.5),
              borderRadius: BorderRadius.circular(14)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(dayLetters[d.weekday - 1],
                style: TextStyle(fontSize: 11.5, height: 1.1, fontWeight: FontWeight.w700, color: p.sub)),
            Text('${d.day}',
                style: TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w800, color: p.ink)),
            Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                    color: store.prepare(d) ? _ampoule : Colors.transparent, shape: BoxShape.circle)),
          ]),
        ),
      ),
    );
  }

  /// Une tâche de ce jour-là. Un appui choisit son heure et son thème ; une tâche simple ouvre sa fiche.
  Widget _ligne(Pal p, Ligne x) {
    final d = day, t = x.tache!;
    final theme = t.seRefait && t.themesOn(d).isNotEmpty;
    return InkWell(
      onTap: () => t.seRefait ? mettreUnJour(context, ScaffoldMessenger.of(context), t, d) : openTask(context, t),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 3, 8, 3),
        child: Row(children: [
          // Son heure ce jour-là, à choisir ou à changer d'un appui.
          Semantics(
            button: true,
            label: x.placee ? '${hm(x.debut!)}, changer l\'heure' : 'Choisir l\'heure',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => reglerHeure(context, x, d),
              child: Container(
                width: 60,
                height: 40,
                alignment: Alignment.center,
                child: x.placee
                    ? Text(heureChiffres(x.debut!),
                        style: TextStyle(fontSize: 14, fontFeatures: const [FontFeature.tabularFigures()], fontWeight: FontWeight.w600, color: p.ink))
                    : const Icon(Icons.more_time_rounded, size: 22, color: Color(0xFFF59E0B)),
              ),
            ),
          ),
          TypeDot.of(t, size: 30),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NomEtDuree(
                  Text(titreDuJour(t, d, store.tasks),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: p.ink)),
                  x.placee ? x.duree : 0),
              if (t.seRefait) ThemeLine(t, d),
            ]),
          ),
          // Sa date limite est ce jour-là : le jour est déjà écrit au-dessus.
          if (t.runs && t.deadline == ymd(d))
            Icon(Icons.flag_rounded, semanticLabel: 'Dernier jour', size: 18, color: prioColors[0])
          else if (t.runs)
            DeadlineChip(t),
          if (t.seRefait)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(theme ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
                  size: 21, color: theme ? _ampoule : p.sub),
            ),
          IconButton(
            tooltip: 'Retirer de ce jour',
            onPressed: () => _retirer(t, d),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 20, color: p.sub),
          ),
        ]),
      ),
    );
  }

  /// De ce jour-là seulement. La ligne s'en va : on dit où elle est, avec de quoi revenir en arrière.
  void _retirer(Task t, DateTime d) {
    HapticFeedback.mediumImpact();
    final ou = t.repeats
        ? (ymd(d) == ymd(demain()) ? 'Pas demain' : 'Pas le ${d.day} ${shortMonths[d.month - 1]}')
        : (t.deadline == ymd(d) ? 'Sans date limite' : 'To do');
    sayUndo(ScaffoldMessenger.of(context), '$ou : ${t.title}', store.retirerDu(t, d));
  }

  Future<void> _ajouter(BuildContext context) async {
    final d = day;
    final t = await sheet<Task>(context, AjoutJour(d));
    if (t == null || !context.mounted) return;
    if (t.skippedOn(d)) {
      // Retirée de ce jour, elle y revient comme elle était.
      store.remettreLe(t, d);
      if (store.prevuLe(d).contains(t)) return;
    }
    await mettreUnJour(context, ScaffoldMessenger.of(context), t, d);
  }
}

/// Le « + » d'un jour : ce qui en a été retiré, ce qui n'y vient pas d'habitude, puis le To do.
class AjoutJour extends StatelessWidget {
  final DateTime day;
  const AjoutJour(this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final la = {for (final t in store.prevuLe(day)) t.id};
    final reste = [
      for (final t in store.tasks)
        if (!t.deleted && !la.contains(t.id) && t.meta['apercuIdees'] != true && t.meta['agenda'] == null && t.seReprend) t
    ]..sort((a, b) => a.prio != b.prio ? a.prio.compareTo(b.prio) : a.rank.compareTo(b.rank));
    Widget groupe(String nom, Iterable<Task> l) => l.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 2),
              child: Text(nom,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub)),
            ),
            for (final t in l)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.pop(context, t),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    TypeDot.of(t, size: 30),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(t.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink)),
                    ),
                    PrioChip(t.prio),
                  ]),
                ),
              ),
          ]);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(longDate(day), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
      if (reste.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text('Tout est déjà dans ce jour.', style: TextStyle(fontSize: 14.5, color: p.sub))),
      groupe('Retirées de ce jour', reste.where((t) => t.repeats && t.skippedOn(day))),
      groupe('Récurrentes', reste.where((t) => t.seRefait && !(t.repeats && t.skippedOn(day)))),
      groupe('To do', reste.where((t) => !t.seRefait)),
    ]);
  }
}

/// Le thème d'une tâche pour un jour : une de ses idées, ou un sujet écrit ici. Un appui sur une idée
/// la choisit et referme ; les vidéos qui se tournent à la file se cochent à plusieurs.
/// `avecHeure` : son heure se choisit au-dessus et un bouton valide les deux ; aujourd'hui, elle tient sur une ligne,
/// pour voir ses idées tout de suite. `heure` : celle qu'il a déjà touchée.
class ThemeSheet extends StatefulWidget {
  final Task task;
  final DateTime day;
  final bool avecHeure, quitte;
  final int? heure;
  const ThemeSheet(this.task, this.day, {this.avecHeure = false, this.quitte = false, this.heure, super.key});
  @override
  State<ThemeSheet> createState() => _ThemeSheetState();
}

class _ThemeSheetState extends State<ThemeSheet> {
  final champ = TextEditingController();
  Task get t => widget.task;
  late final aujourdhui = DateTime.now();
  // Encore à faire aujourd'hui : elle peut quitter Today pour ce jour-là.
  late final part = widget.avecHeure && ymd(widget.day) != ymd(aujourdhui) && resteAujourdhui(t);
  // D'office quand il la déplace, ou qu'elle ne vient pas ce jour-là d'elle-même.
  late bool quitte = part && (widget.quitte || !t.dueOn(widget.day, kids: store.kidsOn(widget.day)));
  // Le thème d'aujourd'hui part avec elle, à côté de ceux qu'elle avait déjà ce jour-là.
  late final emporte = part && quitte ? t.themesPoses(aujourdhui) : const <String>[];
  late final choix = {...t.themesPoses(widget.day), ...emporte};
  late final proposes = [
    for (final x in emporte) if (!t.themesPoses(widget.day).contains(x)) t.ideeDe(x),
    for (final i in t.themesProposes(widget.day)) if (!emporte.contains(i['texte']) || t.themesPoses(widget.day).contains(i['texte'])) i,
  ];
  // Chaque idée compte : on en prévoit autant qu'on veut en faire.
  late final plusieurs = t.faceCam ||
      (widget.avecHeure && (choix.length > 1 || (t.ideesComptent && t.suggestions.isNotEmpty)));
  bool get auj => ymd(widget.day) == ymd(aujourdhui);
  // À cocher à plusieurs avec l'heure au-dessus : une ligne par idée, comme pour les cocher faites (idees.dart).
  bool get serre => plusieurs && widget.avecHeure;
  String? depliee; // l'idée lue en entier
  late final jour = store.journee(widget.day);
  late int heure = widget.heure ?? heureProposee(jour, store.journee(), t, widget.day);
  Ligne get ligne => jour.where((x) => x.tache == t).firstOrNull ?? aPlacer(t, widget.day);
  late final avant = t.prepareeLe(widget.day) ? choix.toSet() : <String>{};

  @override
  void dispose() {
    champ.dispose();
    super.dispose();
  }

  /// Déjà tournée ; une idée devenue une vidéo de Publier, elle, peut encore se prévoir.
  bool get dejaFaite {
    final i = t.themesIdees ? t.ideeDite(champ.text) : null;
    return i?['etat'] == 'faite' && i?['video'] == null;
  }

  String get ecrit => dejaFaite ? '' : ideePropre(champ.text);

  /// Son heure et son thème, d'un coup.
  void valider() {
    HapticFeedback.mediumImpact();
    final l = plusieurs || ecrit.isEmpty ? {...choix, if (ecrit.isNotEmpty) ecrit} : {ecrit};
    Navigator.pop(context,
        store.prevoirA(t, widget.day, heure, themes: l, quitte: quitte ? aujourdhui : null));
  }

  void choisir(Iterable<String> l) {
    HapticFeedback.selectionClick();
    store.prevoir(t, widget.day, l);
    Navigator.pop(context);
  }

  void ajouter() {
    if (ecrit.isEmpty) return;
    setState(() {
      final x = '${t.ideeDite(ecrit)?['texte'] ?? ecrit}';
      if (!proposes.any((i) => i['texte'] == x)) proposes.insert(0, {'texte': x});
      choix.add(x);
      champ.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final theme = TextField(
      controller: champ,
      autofocus: proposes.isEmpty && !widget.avecHeure,
      minLines: 1,
      maxLines: 3,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => plusieurs ? ajouter() : (ecrit.isEmpty || widget.avecHeure ? null : choisir([ecrit])),
      decoration: InputDecoration(
        hintText: serre ? 'Idée nouvelle' : 'Thème',
        errorText: !dejaFaite
            ? null
            : t.ideeDite(champ.text)?['realiseeLe'] == null
            ? 'Cette idée est dans tes archives'
            : 'Cette idée est déjà faite',
        prefixIcon: const Icon(Icons.lightbulb_rounded, color: _ampoule, size: 22),
        suffixIcon: plusieurs && ecrit.isNotEmpty
            ? IconButton(
                tooltip: 'Ajouter un autre thème',
                onPressed: ajouter,
                icon: const Icon(Icons.add_circle_rounded))
            : null,
      ),
    );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        TypeDot.of(t, size: 34),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w900, color: p.ink)),
            Text(auj ? 'Aujourd\'hui' : longDate(widget.day), style: TextStyle(fontSize: 13.5, color: p.sub)),
          ]),
        ),
        IconButton(
            tooltip: 'Fermer', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ]),
      const SizedBox(height: 10),
      if (!widget.avecHeure) ...[theme, const SizedBox(height: 4)],
      // Avec l'heure, tout défile ensemble : les heures ne prennent pas la place des idées.
      Flexible(
        child: SingleChildScrollView(
          child: Column(children: [
            if (widget.avecHeure) ...[
              HeureGrille(heure, (h) => setState(() => heure = h),
                  prises: heuresPrises(jour, sauf: ligne.cle), plie: auj),
              const SizedBox(height: 12),
              theme,
              const SizedBox(height: 4),
            ],
            for (final i in proposes) _idee(p, i),
          ]),
        ),
      ),
      if (part && t.repeats)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: quitte,
          onChanged: (v) => setState(() => quitte = v),
          title: Text('Retirer d\'aujourd\'hui',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
        ),
      const SizedBox(height: 8),
      if (widget.avecHeure)
        FilledButton(
            onPressed: dejaFaite ? null : valider,
            child: Text('Mettre à ${hm(poser(jour, ligne, heure).heure)}'))
      else if (plusieurs)
        FilledButton(
          onPressed: ecrit.isEmpty && choix.length == avant.length && choix.containsAll(avant)
              ? null
              : () => choisir([...choix, if (ecrit.isNotEmpty) ecrit]),
          child: const Text('Enregistrer'),
        )
      else if (ecrit.isNotEmpty)
        FilledButton(onPressed: () => choisir([ecrit]), child: const Text('Enregistrer'))
      else if (avant.isNotEmpty)
        TextButton(onPressed: () => choisir(const []), child: const Text('Retirer le thème')),
    ]);
  }

  Widget _idee(Pal p, Map<String, dynamic> i) {
    final x = '${i['texte']}';
    final on = choix.contains(x);
    final ailleurs = quitte && emporte.contains(x) ? null : t.themePrevu(x, sauf: widget.day);
    final ouverte = depliee == x;
    final jour = ailleurs == null
        ? null
        : Text(shortDay(ailleurs), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.sub));
    final ligne = ListTile(
      key: ValueKey(x),
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: serre ? VisualDensity.compact : null,
      horizontalTitleGap: serre ? 8 : null,
      selected: on,
      title: serre
          ? SujetIdee(i, t, lignes: ouverte ? null : 1, style: TextStyle(fontSize: 14, color: p.ink))
          : Text(sujet(i),
              style: TextStyle(fontSize: 14.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: p.ink)),
      subtitle: serre ? null : sousIdee(context, i, t, avecJour: false),
      leading: Icon(
          on
              ? (plusieurs ? Icons.check_box_rounded : Icons.radio_button_checked_rounded)
              : (plusieurs ? Icons.check_box_outline_blank_rounded : Icons.radio_button_unchecked_rounded),
          size: 23,
          color: on ? _violet : p.sub),
      trailing: serre && (x.length > 34 || trameDite(i).isNotEmpty)
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              ?jour,
              SizedBox(
                width: 34,
                child: IconButton(
                  tooltip: ouverte ? 'Replier' : 'Lire en entier',
                  onPressed: () => setState(() => depliee = ouverte ? null : x),
                  icon: Icon(ouverte ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: p.sub),
                  padding: EdgeInsets.zero,
                ),
              ),
            ])
          : jour,
      onTap: () {
        if (!plusieurs && !widget.avecHeure) return choisir([x]);
        setState(() {
          if (on) {
            choix.remove(x);
          } else {
            if (!plusieurs) choix.clear();
            choix.add(x);
          }
        });
      },
    );
    return !ouverte
        ? ligne
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ligne,
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 4, 10), child: Fiche(t, idea: i)),
          ]);
  }
}
