import 'fiche.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'file_idees.dart';
import 'tout.dart';
import 'genres_idees.dart';
import 'icones.dart';
import 'ui.dart';
import 'package:flutter/services.dart';
export 'file_idees.dart';
export 'genres_idees.dart';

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

  // La dernière idée rangée : l'écran y va, et elle s'éclaire un instant.
  (String, String)? posee;
  final la = GlobalKey();

  void montrer(Task t, String texte) {
    setState(() => posee = (t.id, texte));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = la.currentContext;
      if (c == null || !c.mounted) return;
      Scrollable.ensureVisible(c,
          alignment: .4, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    });
  }

  Future<void> add(Task t) async {
    final r = await sheet<(Task, String)>(context, NouvelleIdee(t));
    if (r != null && mounted) montrer(r.$1, r.$2);
  }

  void ranger(Task t, String texte, String genre) {
    final ou = changerGenre(texte, genre, t);
    if (ou != t) montrer(ou, texte);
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
              title: SujetIdee(i, t),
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
            Eclair(
              key: posee == (t.id, '${i['texte']}') ? la : ValueKey((t.id, i['texte'])),
              actif: posee == (t.id, '${i['texte']}'),
              child: ExpansionTile(
                initiallyExpanded: pick && t.themesOn(jour).contains(i['texte']),
                tilePadding: EdgeInsets.zero,
                title: SujetIdee(i, t),
                subtitle: sousIdee(ctx, i),
                children: [
                  Fiche(t, idea:i),
                  if (!history && !pick)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
                      child: GenresIdee(genreIdee(i, t), (g) => ranger(t, i['texte'], g)),
                    ),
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

/// Le sujet d'une idée, avec l'icône de sa catégorie quand la tâche ne la dit pas déjà.
class SujetIdee extends StatelessWidget {
  final Map<String, dynamic> idee;
  final Task tache;
  final TextStyle style;
  const SujetIdee(this.idee, this.tache, {this.style = const TextStyle(fontSize: 14), super.key});
  @override
  Widget build(BuildContext context) {
    final k = iconeIdee(idee, tache);
    final texte = Text(sujet(idee), style: style);
    return k == null
        ? texte
        : Row(children: [TypeDot(k, size: 22), const SizedBox(width: 9), Expanded(child: texte)]);
  }
}

/// Ce qui vient d'être rangé s'éclaire un instant, puis s'éteint.
class Eclair extends StatelessWidget {
  final bool actif;
  final Widget child;
  const Eclair({required this.actif, required this.child, super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: actif ? .22 : 0, end: 0),
    duration: Duration(milliseconds: actif ? 1800 : 0),
    curve: Curves.easeIn,
    builder: (_, v, enfant) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Pal.of(context).accent.withValues(alpha: v),
      ),
      child: enfant,
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// La catégorie d'une idée : une ligne d'icônes, chacune avec son nom dessous.
class GenresIdee extends StatelessWidget {
  final String? genre;
  final ValueChanged<String> onChanged;
  const GenresIdee(this.genre, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final p = Pal.of(context);
      final large = box.maxWidth / genresIdee.length;
      final cote = (large - 6).clamp(28.0, 42.0);
      return Row(
        children: [
          for (final MapEntry(:key, value: (nom, look)) in genresIdee.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: genre == key,
                label: nom,
                excludeSemantics: true,
                onTap: () => onChanged(key),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(key);
                  },
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: cote,
                        height: cote,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(cote * .28),
                          color: genre == key ? lookColor(look) : lookColor(look).withValues(alpha: .13),
                        ),
                        child: Icon(
                          lookIcon(look),
                          size: cote * .58,
                          color: genre == key ? Colors.white : lookColor(look),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          nom,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: genre == key ? FontWeight.w900 : FontWeight.w600,
                            color: genre == key ? p.ink : p.sub,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Une idée de vidéo : ce qu'elle est, et sa catégorie, qui la range au bon endroit.
class NouvelleIdee extends StatefulWidget {
  final Task de;
  const NouvelleIdee(this.de, {super.key});
  @override
  State<NouvelleIdee> createState() => _NouvelleIdeeState();
}

class _NouvelleIdeeState extends State<NouvelleIdee> {
  final champ = TextEditingController(), focus = FocusNode();
  // « YouTube » les prend toutes : là, c'est à lui de dire laquelle.
  late String? genre = switch (genreDe(widget.de)) { 'youtube' => null, final g => g };
  String? erreur;
  bool manque = false;

  @override
  void dispose() {
    champ.dispose();
    focus.dispose();
    super.dispose();
  }

  void ajouter() {
    final texte = ideePropre(champ.text), g = genre;
    if (texte.isEmpty || g == null) {
      HapticFeedback.heavyImpact();
      setState(() {
        erreur = texte.isEmpty ? 'Écris ton idée' : null;
        manque = g == null;
      });
      focus.requestFocus();
      return;
    }
    final t = noterIdee(texte, g, widget.de);
    if (t == null) {
      setState(() => erreur = 'Déjà dans tes idées');
      focus.requestFocus();
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context, (t, texte));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Idée de vidéo',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink),
              ),
            ),
            IconButton(
              tooltip: 'Fermer',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: champ,
          focusNode: focus,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) {
            if (erreur != null) setState(() => erreur = null);
          },
          // La touche « OK » garde le clavier tant qu'il manque quelque chose.
          onEditingComplete: ajouter,
          decoration: InputDecoration(hintText: 'Écris ton idée ici', errorText: erreur),
        ),
        const SizedBox(height: 12),
        GenresIdee(
          genre,
          (g) => setState(() {
            genre = g;
            manque = false;
          }),
        ),
        if (manque)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Choisis sa catégorie',
              style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: ajouter, child: const Text('Ajouter')),
      ],
    );
  }
}
