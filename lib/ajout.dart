// Ajouter : un « + » en haut à droite de chaque bloc de l'ordre du jour. Il ajoute là où il est : dans
// Today une tâche du jour à son heure (ou un rappel, par la cloche), dans To do une tâche à terme, dans
// À venir une tâche au jour choisi. La place du « + » dit déjà où ça va. Celui de Today montre d'abord ce qui
// existe (la face cam et ses idées, la story…) ; écrire cherche dedans, ou crée une tâche nouvelle.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'echanger.dart';
import 'heures.dart';
import 'huit.dart';
import 'icones.dart';
import 'models.dart';
import 'prevoir.dart';
import 'rappels.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'types.dart';
import 'ui.dart';

/// Le « + » d'un bloc, au bout de son en-tête : un rond de la couleur du bloc. Il reste là quand le bloc
/// est refermé, et ne descend pas quand la liste s'allonge.
class AddPlus extends StatelessWidget {
  final String tip;
  final Color color;
  final VoidCallback onTap;
  const AddPlus(this.tip, this.color, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tip,
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          // Sur le jaune, un « + » blanc ne se verrait pas.
          child: Icon(Icons.add_rounded,
              size: 22,
              color: color.computeLuminance() > .4 ? Pal.of(context).onAccent : Colors.white),
        ),
      );
}

/// La saisie rapide d'une tâche : ce qu'il y a à faire, son type, et dans quelle boîte elle va.
/// « Tous les réglages » ouvre la fiche entière (retour, échéance, compte…) avec ce qui est écrit.
///
/// Ouverte par un « + », elle sait déjà ce qu'on ajoute (`into`) : une tâche du jour, une tâche du To do
/// avec sa priorité, et depuis le récap une éphémère qui choisit ses jours, une persistante sa boîte.
class AddTaskSheet extends StatefulWidget {
  final String into; // 'today', 'todo', 'e' : éphémère, 'p' : persistante, '' : on choisit sa boîte
  /// Un jour passé, depuis l'historique : la tâche est notée faite ce jour-là, avec son compte.
  final DateTime? doneOn;
  final int? heure; // l'heure libre touchée dans la journée
  const AddTaskSheet({this.into = '', this.doneOn, this.heure, super.key});
  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet> {
  final text = TextEditingController();
  final focus = FocusNode();
  bool need = false; // « Ajouter » pressé alors que rien n'est écrit
  String type = 'video';
  late String box = widget.into == 'today' ? 'today' : 'todo';
  int prio = 0; // dans To do : P0, que le filtre montre d'office, sauf s'il en choisit une autre
  List<int> days = [DateTime.now().weekday]; // les jours où une éphémère revient
  int n = 1; // ce qu'elle a compté, pour une tâche faite un jour passé
  late final jour = store.journee();
  late int heure = widget.heure ?? heureLibre(jour, DateTime.now());
  // Ce qui existe déjà et peut entrer dans la journée, comme pour ⇄.
  late final existe = widget.into == 'today'
      ? remplacants(jour, null, DateTime.now(), taches: store.tasks, agenda: store.schedule)
      : const <Ligne>[];
  String get ecrit => text.text.trim();
  bool get neuve => existe.isEmpty || ecrit.isNotEmpty; // il en écrit une nouvelle
  bool get now => box == 'today' && !repeats && !past; // elle entre dans la journée, à son heure
  bool get repeats => widget.into == 'e';
  bool get placed => widget.into == 'today' || widget.into == 'todo'; // sa boîte est déjà dite
  bool get past => widget.doneOn != null;
  bool get later => box == 'todo' && !repeats && !past; // elle va dans To do

  /// Sa priorité. Mise dans Today et pas faite, elle retourne dans To do le lendemain : en P0,
  /// pour qu'elle y soit sous les yeux.
  int get level => repeats || past ? 2 : (later ? prio : 0);

  /// Ce qu'on compte en notant après coup ce qui a été fait : les approches d'une sortie dans
  /// la rue, les maximes, les vidéos. Sinon, ce que le type compte d'office.
  static const pastUnits = {
    'drague': 'approches',
    'micro': 'approches',
    'maxime': 'maximes',
    'video': 'vidéos',
  };
  String? get unit => past ? pastUnits[type] ?? typeUnits[type] : typeUnits[type];

  /// « hier », « le 14 déc. » : le jour où c'est noté fait.
  String get pastDay {
    final d = widget.doneOn!, t = DateTime.now();
    if (ymd(d) == ymd(DateTime(t.year, t.month, t.day - 1))) return 'hier';
    if (ymd(d) == ymd(t)) return 'aujourd\'hui';
    return 'le ${d.day} ${shortMonths[d.month - 1]}';
  }

  /// La catégorie d'une tâche posée d'ici, d'après son type.
  static const homes = {
    'video': 'Contenu',
    'micro': 'Contenu',
    'maxime': 'Contenu',
    'theatre': 'Destiny',
    'drague': 'Personnel',
    'menage': 'Personnel',
    'admin': 'Mission',
    'appel': 'Mission',
    'rappel': 'Personnel',
  };

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  /// Ce qui existe, réduit à ce qu'il écrit : chaque mot doit s'y trouver.
  List<Ligne> get trouvees {
    final mots = sansAccents(ecrit).split(RegExp(r'\s+'));
    return [for (final y in existe) if (mots.every(sansAccents(y.nom).contains)) y];
  }

  /// Met dans la journée une tâche qui existe : son heure, et ses idées si elle en a.
  void reprendre(Ligne y) {
    HapticFeedback.selectionClick();
    final says = ScaffoldMessenger.of(context);
    final ecran = Navigator.of(context, rootNavigator: true).context;
    Navigator.pop(context);
    mettreLigne(ecran, says, y, DateTime.now(), heure: widget.heure);
  }

  void add() {
    final title = cap(text.text.trim());
    if (title.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => need = true);
      focus.requestFocus();
      return;
    }
    HapticFeedback.mediumImpact();
    final today = now;
    final u = unit;
    final t = Task(
      title: title,
      domain: homes[type] ?? 'Personnel',
      priority: level,
      // Un appel du jour passe devant tout ; un appel à passer un jour attend dans To do.
      call: type == 'appel' && today,
      pickedOn: today ? ymd(DateTime.now()) : null,
      source: 'Bim',
      meta: {
        'type': type,
        'compte': ?u,
        if (today) 'heures': {ymd(DateTime.now()): heure},
        if (repeats) ...{'repete': 'jours', 'depuis': ymd(DateTime.now()), 'jours': days},
      },
    );
    past ? store.addDone(t, widget.doneOn!, n) : store.add(t);
    // Ce qui était à cette heure-là passe après elle.
    final mise = today && !repeats ? store.mettre(aPlacer(t, DateTime.now()), DateTime.now(), heure) : null;
    // Depuis le récap ou l'historique, la ligne apparaît sous les yeux : rien à annoncer.
    if (repeats || widget.into == 'p' || past) return Navigator.pop(context);
    final says = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    says
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(
              mise != null
                  ? ditMise(mise, title)
                  : '${today ? hm(heure) : 'To do · ${prioNames[prio]}'} : $title',
              maxLines: 1, overflow: TextOverflow.ellipsis)));
  }

  void more() {
    final draft = cap(text.text.trim());
    final nav = Navigator.of(context);
    nav.pop();
    sheet(
        nav.context,
        TaskSheet(
            draft: draft,
            draftType: type,
            today: now,
            draftHeure: now ? heure : null,
            draftPrio: level,
            draftDays: repeats ? days : const []));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final red = need
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: prioColors[0], width: 1.5))
        : null;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Icon(past ? Icons.event_available_rounded : Icons.add_task_rounded,
                color: p.accent, size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(
                past
                    ? 'Fait $pastDay'
                    : switch (widget.into) {
                        'e' => 'Nouvelle éphémère',
                        'p' => 'Nouvelle persistante',
                        'today' => 'Ajouter à Today',
                        'todo' => 'Nouvelle tâche · To do',
                        _ => 'Nouvelle tâche',
                      },
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
            // Rien à faire, juste à ne pas oublier : un rappel, à la même place dans la journée.
            if (widget.into == 'today')
              RoundAct(Icons.notifications_active_rounded, 'Plutôt un rappel', rappelColor, () {
                final nav = Navigator.of(context);
                nav.pop();
                openReminder(nav.context);
              }, size: 40),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: text,
            focusNode: focus,
            // Ce qui existe se lit d'abord : le clavier en cacherait la moitié.
            autofocus: existe.isEmpty,
            onChanged: (_) => setState(() => need = false),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => add(),
            style: TextStyle(fontSize: 17, color: p.ink),
            decoration: InputDecoration(
                enabledBorder: red,
                focusedBorder: red,
                prefixIcon: existe.isEmpty ? null : Icon(Icons.search_rounded, size: 22, color: p.sub),
                hintText: need
                    ? 'Écris d\'abord ta tâche ici'
                    : existe.isEmpty
                        ? 'Écris ta tâche ici'
                        : 'Chercher, ou nouvelle tâche',
                hintStyle: TextStyle(color: need ? prioColors[0] : p.sub)),
          ),
          if (existe.isNotEmpty) ..._existantes(p),
          if (neuve) ..._nouvelle(p),
        ]);
  }

  List<Widget> _existantes(Pal p) {
    final l = trouvees, dans = {for (final y in jour) y.cle};
    final refait = [for (final y in l) if (y.tache?.seRefait != false) y];
    final todo = [for (final y in l) if (y.tache?.seRefait == false) y];
    Widget ligne(Ligne y) => LigneExistante(y, () => reprendre(y), heure: dans.contains(y.cle) ? y.debut : null);
    return [
      if (l.isNotEmpty) const SizedBox(height: 8),
      for (final y in refait) ligne(y),
      if (todo.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 2),
            child: Text('To do', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: p.sub))),
      for (final y in todo) ligne(y),
    ];
  }

  List<Widget> _nouvelle(Pal p) => [
          const SizedBox(height: 14),
          if (repeats)
            // Il reste toujours un jour : sans aucun, elle ne reviendrait jamais.
            DayPills(days, typeColor(type), (d) {
              final l = days.contains(d) ? (days.toList()..remove(d)) : (days.toList()..add(d));
              if (l.isNotEmpty) setState(() => days = l..sort());
            }, indent: false)
          else if (!past && !placed)
            Segmented(const {'today': 'Today', 'todo': 'To do'}, box,
                (v) => setState(() => box = v),
                expand: true),
          if (now) ...[
            if (!placed) const SizedBox(height: 12),
            HeureGrille(heure, (h) => setState(() => heure = h), prises: heuresPrises(jour), plie: true),
            const SizedBox(height: 14),
          ],
          if (later) ...[
            if (!placed) const SizedBox(height: 10),
            Center(child: PrioPicks(prio, (i) => setState(() => prio = i))),
          ],
          if (!past && !now && (later || !placed)) const SizedBox(height: 14),
          Row(children: [
            for (final k in typeOrder)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => type = k),
                  child: Opacity(
                    opacity: type == k ? 1 : .42,
                    child: Column(children: [
                      TypeDot(k, size: type == k ? 34 : 30),
                      const SizedBox(height: 3),
                      // Neuf types côte à côte : un nom trop long se resserre plutôt que d'être coupé.
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(typeShort(k),
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: type == k ? typeColor(k) : p.sub)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
          if (past && unit != null) ...[
            const SizedBox(height: 16),
            _Count(
                ask: 'Combien ${RegExp('^[aeiouyhâàéèêëîïôûü]').hasMatch(unit!) ? 'd\'' : 'de '}$unit',
                n: n,
                color: typeColor(type),
                onChanged: (v) => setState(() => n = v)),
          ],
          const SizedBox(height: 18),
          Row(children: [
            // Une tâche faite un jour passé se règle ensuite depuis sa ligne.
            if (!past)
              TextButton.icon(
                  onPressed: more,
                  icon: Icon(Icons.tune_rounded, size: 19, color: p.sub),
                  label: const Text('Tous les réglages')),
            const Spacer(),
            FilledButton(
                onPressed: add,
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16)),
                child: const Text('Ajouter',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          ]),
        ];
}

/// Combien, pour une tâche notée faite après coup : moins, le nombre, plus.
class _Count extends StatelessWidget {
  final String ask;
  final int n;
  final Color color;
  final ValueChanged<int> onChanged;
  const _Count(
      {required this.ask, required this.n, required this.color, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(children: [
      Expanded(
        child: Text('$ask ?',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.sub)),
      ),
      IconButton(
          onPressed: n > 1 ? () => onChanged(n - 1) : null,
          tooltip: 'Un de moins',
          icon: Icon(Icons.remove_circle_outline_rounded, size: 28, color: n > 1 ? color : p.line)),
      SizedBox(
        width: 48,
        child: Text('$n',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: color)),
      ),
      IconButton(
          onPressed: () => onChanged(n + 1),
          tooltip: 'Un de plus',
          icon: Icon(Icons.add_circle_outline_rounded, size: 28, color: color)),
    ]);
  }
}
