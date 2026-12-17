// Ajouter : les icônes qui flottent en bas à droite de l'ordre du jour, une pour une tâche, une pour
// un rappel, et une pour un événement Google quand le Mac a le droit d'en écrire. Pas de mot
// dessus. Chacune ouvre sa saisie.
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

/// La hauteur que prennent ces icônes au-dessus de celles du bas.
double get addSpace => agendas.writable.isEmpty ? 112 : 170;

class AddButtons extends StatelessWidget {
  const AddButtons({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget round(String tip, IconData icon, Color color, VoidCallback onTap) => Tooltip(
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
                  onTap();
                },
                child: SizedBox(width: 48, height: 48, child: Icon(icon, size: 24, color: color)),
              ),
            ),
          ),
        );
    return Positioned(
      right: 14,
      // Juste au-dessus des quatre vues, sous le pouce.
      bottom: MediaQuery.paddingOf(context).bottom + 4,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (agendas.writable.isNotEmpty) ...[
          round('Nouvel événement', Icons.edit_calendar_rounded,
              agendas.colorOf('${agendas.writable.first['id']}'), () => openEvent(context)),
          const SizedBox(height: 10),
        ],
        round('Nouveau rappel', Icons.add_alert_rounded, typeColor('rappel'),
            () => openReminder(context)),
        const SizedBox(height: 10),
        round('Nouvelle tâche', Icons.add_task_rounded, p.accent,
            () => sheet(context, const AddTaskSheet())),
      ]),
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
