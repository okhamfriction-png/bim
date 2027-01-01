import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'fiche.dart';
import 'file_idees.dart';
import 'genres_idees.dart';
import 'icones.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'ui.dart';
export 'carnet_idees.dart';
export 'file_idees.dart';
export 'genres_idees.dart';

/// Dans une fiche, un message du bas de l'écran ne se verrait pas : l'idée rangée laisse sa place à « Annuler »,
/// jusqu'au geste suivant.
mixin RangeeIci<W extends StatefulWidget> on State<W> {
  int? _place;
  bool _ressortie = false;
  VoidCallback? _revenir;

  void ranger(Task t, Map<String, dynamic> i, int place) => setState(() {
    _ressortie = i['etat'] == 'faite';
    _revenir = rangerIdee(t, i);
    _place = place;
  });

  void oublierRangee() => _place = null;

  List<Widget> avecAnnuler(List<Widget> lignes) {
    final place = _place;
    if (place == null) return lignes;
    final p = Pal.of(context);
    return [...lignes]..insert(
      min(place, lignes.length),
      SizedBox(
        height: 52,
        child: Row(children: [
          Icon(_ressortie ? Icons.unarchive_rounded : Icons.archive_rounded, size: 20, color: p.sub),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_ressortie ? 'Remise dans les idées' : 'Archivée',
                style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: p.sub)),
          ),
          TextButton(
            onPressed: () => setState(() {
              _revenir?.call();
              _place = null;
            }),
            child: const Text('Annuler'),
          ),
        ]),
      ),
    );
  }
}

/// Cocher une tâche de contenu : ce qu'on a tourné, pris dans ses idées ou écrit sur le moment.
class Idees extends StatefulWidget {
  final Task task;
  const Idees({super.key, required this.task});
  @override
  State<Idees> createState() => _IdeesState();
}

class _IdeesState extends State<Idees> with RangeeIci {
  Task get t => widget.task;
  final jour = DateTime.now();
  // Ce qui était prévu aujourd'hui est déjà coché.
  late final videos = {
    if (t.faceCam)
      for (final i in t.suggestions) if (t.themesOn(jour).contains(i['texte'])) '${i['texte']}',
  };
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  final neuves = <String>[];
  final champ = TextEditingController();
  bool all = false;

  @override
  void dispose() {
    champ.dispose();
    super.dispose();
  }

  /// Ce que dit le champ : une idée nouvelle, ou celle de la liste qui dit déjà la même chose.
  /// Rien s'il est vide, ou si l'idée est dans les archives.
  String? get ecrite {
    final deja = t.ideeDite(champ.text);
    if (deja != null) return deja['etat'] == 'faite' ? null : deja['texte'];
    final texte = ideePropre(champ.text);
    return texte.isEmpty ? null : texte;
  }

  /// Une vidéo de plus dans la liste, déjà cochée ; le champ se vide pour la suivante.
  void ajouter() {
    final texte = ecrite;
    if (texte == null) return;
    setState(() {
      if (t.ideeDite(texte) == null && !neuves.contains(texte)) neuves.add(texte);
      videos.add(texte);
      champ.clear();
    });
  }

  void valider() {
    final choix = {if (t.faceCam) ...videos, ?ecrite};
    if (choix.isEmpty) return;
    var neuf = false;
    for (final x in choix) {
      if (t.ajouterIdee(x)) neuf = true;
    }
    if (neuf) store.touch(t);
    Navigator.pop(context, t.faceCam ? choix : choix.first);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TypeDot.of(t, size: 32),
            const SizedBox(width: 10),
            Expanded(child: Text(t.title, style: Theme.of(context).textTheme.titleLarge)),
            IconButton(
              tooltip: 'Fermer',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: 8),
        nouvelle(),
        const SizedBox(height: 4),
        Flexible(child: SingleChildScrollView(child: liste(context))),
        const SizedBox(height: 8),
        pied(),
      ],
    ),
  );

  /// Ce qu'on a tourné n'était pas dans la liste : on l'écrit, et on valide.
  Widget nouvelle() {
    final deja = t.ideeDite(champ.text);
    return TextField(
      controller: champ,
      minLines: 1,
      maxLines: 3,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => t.faceCam ? ajouter() : valider(),
      decoration: InputDecoration(
        hintText: 'Idée nouvelle',
        errorText: deja?['etat'] != 'faite'
            ? null
            : deja?['realiseeLe'] == null
            ? 'Cette idée est dans tes archives'
            : 'Cette idée est déjà faite',
        prefixIcon: const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 22),
        suffixIcon: t.faceCam && ecrite != null
            ? IconButton(
                tooltip: 'Ajouter une autre vidéo',
                onPressed: ajouter,
                icon: const Icon(Icons.add_circle_rounded),
              )
            : null,
      ),
    );
  }

  Widget pied() {
    if (t.faceCam) {
      final n = {...videos, ?ecrite}.length;
      return FilledButton(
        onPressed: n == 0 ? null : valider,
        child: Text('Enregistrer · $n pt${n > 1 ? "s" : ""}'),
      );
    }
    return ecrite != null
        ? FilledButton(onPressed: valider, child: const Text('Enregistrer'))
        : TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Terminer sans archiver'),
          );
  }

  Widget liste(BuildContext context) {
    final items = [
      for (final x in neuves) {'texte': x},
      ...t.suggestionsLe(jour).where((i) => !neuves.contains(i['texte'])),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...avecAnnuler([
          for (final (n, i) in items.take(t.faceCam || all ? items.length : 3).indexed)
            t.faceCam ? aCocher(context, i, n) : aOuvrir(context, i, n),
        ]),
        if (!t.faceCam && items.length > 3)
          TextButton(
            onPressed: () => setState(() {
              all = !all;
              oublierRangee();
            }),
            child: Text(all ? 'Voir les trois premières' : 'Toutes les idées (${items.length})'),
          ),
      ],
    );
  }

  Widget aCocher(BuildContext context, Map<String, dynamic> i, int n) => CheckboxListTile(
    key: ValueKey(i['texte']),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: SujetIdee(i, t),
    subtitle: sousIdee(context, i, t),
    value: videos.contains(i['texte']),
    // Écrite à l'instant, elle n'est pas encore dans la liste : la décocher suffit.
    secondary: neuves.contains(i['texte'])
        ? null
        : BoutonRanger(() {
            videos.remove(i['texte']);
            ranger(t, i, n);
          }),
    onChanged: (v) => setState(() => v == true ? videos.add(i['texte']) : videos.remove(i['texte'])),
  );

  Widget aOuvrir(BuildContext context, Map<String, dynamic> i, int n) => ExpansionTile(
    key: ValueKey(i['texte']),
    initiallyExpanded: t.themesOn(jour).contains(i['texte']),
    tilePadding: EdgeInsets.zero,
    title: SujetIdee(i, t),
    subtitle: sousIdee(context, i, t),
    trailing: BoutonRanger(() => ranger(t, i, n)),
    children: [
      Fiche(t, idea: i),
      FilledButton(
        onPressed: () => Navigator.pop(context, i['texte']),
        child: const Text('J’ai réalisé cette idée'),
      ),
    ],
  );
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
