// Ajouter : un « + » en couleur à droite des quatre vues. Touché, il ouvre au-dessus de lui une
// icône pour une tâche, une pour un rappel, et une pour un événement Google quand le Mac a le droit
// d'en écrire. Pas de mot dessus. Chacune ouvre sa saisie.
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'evenement.dart';
import 'google.dart';
import 'models.dart';
import 'rappels.dart';
import 'store.dart';
import 'tout.dart';
import 'types.dart';
import 'ui.dart';

/// Les couleurs du « + » : celles de ce qu'il ajoute, tâche, rappel, événement.
List<Color> addColors(Pal p) => [
      p.accent,
      typeColor('rappel'),
      if (agendas.writable.isNotEmpty) agendas.colorOf('${agendas.writable.first['id']}'),
    ];

/// Le « + » en couleur, à droite des quatre vues. Il ouvre les trois icônes d'ajout au-dessus de lui.
class AddDockButton extends StatelessWidget {
  final double size;
  const AddDockButton({this.size = 52, super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Ajouter',
        child: Semantics(
          button: true,
          label: 'Ajouter',
          child: _Plus(size: size, onTap: () => openAdd(context)),
        ),
      );
}

/// Le rond en dégradé, avec son « + » blanc qui tourne en « × » quand le choix est ouvert.
class _Plus extends StatelessWidget {
  final double size;
  final VoidCallback onTap;
  final Animation<double>? turn;
  const _Plus({required this.size, required this.onTap, this.turn});
  @override
  Widget build(BuildContext context) {
    final cols = addColors(Pal.of(context));
    final icon = Icon(Icons.add_rounded, size: size * .58, color: Colors.white);
    return Material(
      shape: const CircleBorder(),
      elevation: 7,
      shadowColor: const Color(0x66000000),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight, colors: cols)),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
                child: turn == null
                    ? icon
                    : RotationTransition(
                        turns: Tween(begin: 0.0, end: .125).animate(
                            CurvedAnimation(parent: turn!, curve: Curves.easeOutBack)),
                        child: icon)),
          ),
        ),
      ),
    );
  }
}

/// Ouvre le choix au-dessus du « + », puis la saisie de ce qu'il a touché.
Future<void> openAdd(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null) return;
  final at = box.localToGlobal(Offset.zero) & box.size;
  final pick = await Navigator.of(context).push<String>(PageRouteBuilder(
    opaque: false,
    barrierDismissible: false,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (_, anim, _) => _AddChoice(at: at, anim: anim),
  ));
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'evenement':
      openEvent(context);
    case 'rappel':
      openReminder(context);
    default:
      sheet(context, const AddTaskSheet());
  }
}

class _AddChoice extends StatelessWidget {
  final Rect at; // où est le « + » sur l'écran
  final Animation<double> anim;
  const _AddChoice({required this.at, required this.anim});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final close = Navigator.of(context).pop;
    final items = [
      // Du plus proche du pouce au plus loin.
      ('tache', 'Nouvelle tâche', Icons.add_task_rounded, p.accent),
      ('rappel', 'Nouveau rappel', Icons.add_alert_rounded, typeColor('rappel')),
      if (agendas.writable.isNotEmpty)
        ('evenement', 'Nouvel événement', Icons.edit_calendar_rounded,
            agendas.colorOf('${agendas.writable.first['id']}')),
    ];
    const size = 50.0, gap = 12.0;
    final veil = CurvedAnimation(parent: anim, curve: Curves.easeOut);
    return Stack(children: [
      // Un voile léger et flou : l'écran reste là, juste en retrait. Le toucher referme.
      Positioned.fill(
        child: GestureDetector(
          onTap: () => close(),
          child: AnimatedBuilder(
            animation: veil,
            builder: (_, _) => BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 3 * veil.value, sigmaY: 3 * veil.value),
              child: ColoredBox(color: Colors.black.withValues(alpha: .22 * veil.value)),
            ),
          ),
        ),
      ),
      for (final (i, (key, tip, icon, color)) in items.indexed)
        Positioned(
          left: at.center.dx - size / 2,
          top: at.top - (i + 1) * (size + gap) - 4,
          child: _Rise(
            anim: anim,
            index: i,
            from: (i + 1) * (size + gap) + 4 + (at.height - size) / 2,
            child: Tooltip(
              message: tip,
              child: Semantics(
                button: true,
                label: tip,
                child: Material(
                  color: p.card,
                  shape: CircleBorder(side: BorderSide(color: color, width: 2)),
                  elevation: 7,
                  shadowColor: const Color(0x66000000),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).pop(key);
                    },
                    child: SizedBox(
                        width: size, height: size, child: Icon(icon, size: 24, color: color)),
                  ),
                ),
              ),
            ),
          ),
        ),
      // Le « + » lui-même, devenu « × » : le retoucher referme.
      Positioned.fromRect(
        rect: at,
        child: Tooltip(
          message: 'Fermer',
          child: _Plus(size: at.width, onTap: () => close(), turn: anim),
        ),
      ),
    ]);
  }
}

/// Une icône qui sort du « + » et monte à sa place, l'une après l'autre, avec un léger rebond.
class _Rise extends StatelessWidget {
  final Animation<double> anim;
  final int index;
  final double from; // la distance qui la sépare du « + »
  final Widget child;
  const _Rise({required this.anim, required this.index, required this.from, required this.child});
  @override
  Widget build(BuildContext context) {
    final start = (index * .1).clamp(0.0, .4);
    final move = CurvedAnimation(
        parent: anim,
        curve: Interval(start, (start + .7).clamp(0, 1), curve: Curves.easeOutBack),
        reverseCurve: Curves.easeInCubic);
    final fade = CurvedAnimation(parent: anim, curve: Interval(start, (start + .45).clamp(0, 1)));
    return AnimatedBuilder(
      animation: move,
      builder: (_, c) => Transform.translate(
        offset: Offset(0, from * (1 - move.value)),
        child: Transform.scale(scale: .6 + .4 * move.value.clamp(0, 1.2), child: c),
      ),
      child: FadeTransition(opacity: fade, child: child),
    );
  }
}

/// La saisie rapide d'une tâche : ce qu'il y a à faire, son type, et dans quelle boîte elle va.
/// « Tous les réglages » ouvre la fiche entière (retour, échéance, compte…) avec ce qui est écrit.
///
/// Ouverte par le petit plus du récap, elle sait déjà ce qu'on ajoute (`into`) : une éphémère
/// choisit ses jours, une persistante sa boîte.
class AddTaskSheet extends StatefulWidget {
  final String into; // 'e' : éphémère, 'p' : persistante, '' : depuis l'ordre du jour
  const AddTaskSheet({this.into = '', super.key});
  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet> {
  final text = TextEditingController();
  final focus = FocusNode();
  bool need = false; // « Ajouter » pressé alors que rien n'est écrit
  String type = 'video';
  String box = 'todo'; // 'today' | 'todo'
  List<int> days = [DateTime.now().weekday]; // les jours où une éphémère revient
  bool get repeats => widget.into == 'e';

  /// La catégorie d'une tâche posée d'ici, d'après son type.
  static const homes = {
    'video': 'Contenu',
    'micro': 'Contenu',
    'maxime': 'Contenu',
    'drague': 'Personnel',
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

  void add() {
    final title = cap(text.text.trim());
    if (title.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => need = true);
      focus.requestFocus();
      return;
    }
    HapticFeedback.mediumImpact();
    final today = box == 'today' && !repeats;
    store.add(Task(
      title: title,
      domain: homes[type] ?? 'Personnel',
      // Un appel du jour passe devant tout ; un appel à passer un jour attend dans To do.
      call: type == 'appel' && today,
      pickedOn: today ? ymd(DateTime.now()) : null,
      source: 'Bim',
      meta: {
        'type': type,
        if (typeUnits[type] != null) 'compte': typeUnits[type],
        if (repeats) ...{'repete': 'jours', 'depuis': ymd(DateTime.now()), 'jours': days},
      },
    ));
    // Depuis le récap, la ligne apparaît sous les yeux : rien à annoncer.
    if (widget.into.isNotEmpty) return Navigator.pop(context);
    final says = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    says
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          content: Text('${today ? 'Today' : 'To do'} : $title',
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
            today: box == 'today' && !repeats,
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
            Icon(Icons.add_task_rounded, color: p.accent, size: 26),
            const SizedBox(width: 10),
            Text(
                switch (widget.into) {
                  'e' => 'Nouvelle éphémère',
                  'p' => 'Nouvelle persistante',
                  _ => 'Nouvelle tâche',
                },
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: text,
            focusNode: focus,
            autofocus: true,
            onChanged: (_) => setState(() => need = false),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => add(),
            style: TextStyle(fontSize: 17, color: p.ink),
            decoration: InputDecoration(
                enabledBorder: red,
                focusedBorder: red,
                hintText: need ? 'Écris d\'abord ta tâche ici' : 'Écris ta tâche ici',
                hintStyle: TextStyle(color: need ? prioColors[0] : p.sub)),
          ),
          const SizedBox(height: 14),
          if (repeats)
            // Il reste toujours un jour : sans aucun, elle ne reviendrait jamais.
            DayPills(days, typeColor(type), (d) {
              final l = days.contains(d) ? (days.toList()..remove(d)) : (days.toList()..add(d));
              if (l.isNotEmpty) setState(() => days = l..sort());
            }, indent: false)
          else
            Segmented(const {'today': 'Today', 'todo': 'To do'}, box,
                (v) => setState(() => box = v),
                expand: true),
          const SizedBox(height: 14),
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
                      Text(typeShort(k),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: type == k ? typeColor(k) : p.sub)),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 18),
          Row(children: [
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
        ]);
  }
}
