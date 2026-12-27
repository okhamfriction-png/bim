import 'fiche.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'file_idees.dart';
import 'tout.dart';
export 'file_idees.dart';

class Idees extends StatefulWidget {
  final Task? task;
  const Idees({super.key, this.task});
  @override
  State<Idees> createState() => _IdeesState();
}

class _IdeesState extends State<Idees> {
  final jour = DateTime.now();
  // Ce qui était prévu aujourd'hui est déjà coché.
  late final videos = {
    if (widget.task case final t? when t.faceCam)
      for (final i in t.suggestions) if (t.themesOn(jour).contains(i['texte'])) '${i['texte']}',
  };
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  final neuves = <String>[];
  final champ = TextEditingController();
  bool history = false, all = false;

  @override
  void dispose() {
    champ.dispose();
    super.dispose();
  }

  /// Ce que dit le champ : une idée nouvelle, ou celle de la liste qui dit déjà la même chose.
  /// Rien s'il est vide, ou si l'idée est déjà faite.
  String? ecrite(Task t) {
    final deja = t.ideeDite(champ.text);
    if (deja != null) return deja['etat'] == 'faite' ? null : deja['texte'];
    final texte = ideePropre(champ.text);
    return texte.isEmpty ? null : texte;
  }

  /// Une vidéo de plus dans la liste, déjà cochée ; le champ se vide pour la suivante.
  void ajouter(Task t) {
    final texte = ecrite(t);
    if (texte == null) return;
    setState(() {
      if (t.ideeDite(texte) == null && !neuves.contains(texte)) neuves.add(texte);
      videos.add(texte);
      champ.clear();
    });
  }

  void valider(Task t) {
    final texte = ecrite(t);
    final choix = {if (t.faceCam) ...videos, ?texte};
    if (choix.isEmpty) return;
    var neuf = false;
    for (final x in choix) {
      if (t.ajouterIdee(x)) neuf = true;
    }
    if (neuf) store.touch(t);
    Navigator.pop(context, t.faceCam ? choix : choix.first);
  }

  Future<void> add(Task t) async {
    String text = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.title),
        content: TextField(
          autofocus: true,
          onChanged: (v) => text = v,
          decoration: const InputDecoration(labelText: 'Nouvelle idée'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, text),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    if (t.ajouterIdee(result)) {
      store.touch(t);
      setState(() => all = true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Idée vide ou déjà enregistrée.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (ctx, _) {
      final pick = widget.task;
      final tasks = pick != null
          ? [pick]
          : store.tasks
                .where(
                  (t) =>
                      !t.deleted &&
                      t.meta['apercuIdees'] != true &&
                      (t.idees.isNotEmpty ||
                          (t.meta['formatIdees'] != null &&
                              (t.repeats || t.open))),
                )
                .toList();
      if (pick == null) {
        tasks.sort(
          (a, b) => a.prio == b.prio
              ? a.rank.compareTo(b.rank)
              : a.prio.compareTo(b.prio),
        );
      }
      final tete = Row(
        children: [
          pick != null
              ? TypeDot.of(pick, size: 32)
              : const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pick?.title ?? 'Idées',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.pop(ctx),
            icon: const Icon(Icons.close),
          ),
        ],
      );
      if (pick != null) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tete,
            const SizedBox(height: 8),
            nouvelle(pick),
            const SizedBox(height: 4),
            Flexible(child: SingleChildScrollView(child: group(ctx, pick))),
            const SizedBox(height: 8),
            pied(pick),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tete,
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Idées')),
              ButtonSegment(value: true, label: Text('Archives')),
            ],
            selected: {history},
            onSelectionChanged: (v) => setState(() => history = v.first),
          ),
          if (history &&
              !tasks.any((t) => t.archivees.isNotEmpty))
            const Text('Aucune idée archivée.'),
          for (final t in tasks) group(ctx, t),
        ],
      );
    },
  );

  /// Ce qu'on a tourné n'était pas dans la liste : on l'écrit, et on valide.
  Widget nouvelle(Task t) => TextField(
    controller: champ,
    minLines: 1,
    maxLines: 3,
    keyboardType: TextInputType.text,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.sentences,
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => t.faceCam ? ajouter(t) : valider(t),
    decoration: InputDecoration(
      hintText: 'Idée nouvelle',
      errorText: t.ideeDite(champ.text)?['etat'] == 'faite' ? 'Cette idée est déjà faite' : null,
      prefixIcon: const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 22),
      suffixIcon: t.faceCam && ecrite(t) != null
          ? IconButton(
              tooltip: 'Ajouter une autre vidéo',
              onPressed: () => ajouter(t),
              icon: const Icon(Icons.add_circle_rounded),
            )
          : null,
    ),
  );

  Widget pied(Task t) {
    final texte = ecrite(t);
    if (t.faceCam) {
      final n = {...videos, ?texte}.length;
      return FilledButton(
        onPressed: n == 0 ? null : () => valider(t),
        child: Text('Enregistrer · $n pt${n > 1 ? "s" : ""}'),
      );
    }
    return texte != null
        ? FilledButton(onPressed: () => valider(t), child: const Text('Enregistrer'))
        : TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Terminer sans archiver'),
          );
  }

  Widget group(BuildContext ctx, Task t) {
    final pick = widget.task != null;
    final items = [
      if (pick) for (final x in neuves) {'texte': x},
      ...history
          ? t.archivees
          : (pick ? t.suggestionsLe(jour) : t.suggestions).where((i) => !neuves.contains(i['texte'])),
    ];
    if (history && items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!pick)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Row(children: [
              TypeDot.of(t, size: 26),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '${t.title} · ${items.length}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ]),
          ),
        for (final i in items.take(
          pick && !t.faceCam && !all ? 3 : items.length,
        ))
          if (pick && t.faceCam)
            CheckboxListTile(
              key: ValueKey(i['texte']),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(sujet(i), style: const TextStyle(fontSize: 14)),
              subtitle: sousIdee(ctx, i),
              value: videos.contains(i['texte']),
              onChanged: (v) => setState(() {
                if (v == true) {
                  videos.add(i['texte']);
                } else {
                  videos.remove(i['texte']);
                }
              }),
            )
          else
            ExpansionTile(
              key: ValueKey((t.id, i['texte'])),
              initiallyExpanded: pick && t.themesOn(jour).contains(i['texte']),
              tilePadding: EdgeInsets.zero,
              title: Text(sujet(i), style: const TextStyle(fontSize: 14)),
              subtitle: sousIdee(ctx, i),
              children: [
                Fiche(t, idea:i),
                if (history)
                  TextButton(
                    onPressed: () {
                      t.restaurerIdee(i['texte']);
                      store.touch(t);
                    },
                    child: const Text('Remettre dans les idées'),
                  )
                else if (pick)
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, i['texte']),
                    child: const Text('J’ai réalisé cette idée'),
                  ),
              ],
            ),
        if (pick && !t.faceCam && items.length > 3)
          TextButton(
            onPressed: () => setState(() => all = !all),
            child: Text(
              all
                  ? 'Voir les trois premières'
                  : 'Toutes les idées (${items.length})',
            ),
          ),
        if (!history && !pick)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => add(t),
              child: const Text('＋ Ajouter une idée'),
            ),
          ),
      ],
    );
  }
}
