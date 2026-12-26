import 'fiche.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'store.dart';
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
  final videos = <String>{};
  bool history = false, all = false;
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
          ),
          if (pick == null)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Idées')),
                ButtonSegment(value: true, label: Text('Archives')),
              ],
              selected: {history},
              onSelectionChanged: (v) => setState(() => history = v.first),
            )
          else if (pick.faceCam)
            const Text('Coche chaque vidéo réalisée. Une vidéo = un point.')
          else
            const Text(
              'Choisis le sujet réalisé. Priorité aux idées simples à tourner.',
            ),
          if (history &&
              !tasks.any((t) => t.archivees.isNotEmpty))
            const Text('Aucune idée archivée.'),
          for (final t in tasks) group(ctx, t),
          if (pick?.faceCam == true)
            FilledButton(
              onPressed: videos.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, videos),
              child: Text(
                'Enregistrer · ${videos.length} pt${videos.length > 1 ? "s" : ""}',
              ),
            )
          else if (pick != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Terminer sans archiver'),
            ),
        ],
      );
    },
  );
  Widget group(BuildContext ctx, Task t) {
    final items = history ? t.archivees : t.suggestions;
    final pick = widget.task != null;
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
        if (!history)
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
