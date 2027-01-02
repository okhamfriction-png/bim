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
import 'trame.dart';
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

/// Cocher une tâche de contenu : ce qu'on a fait, pris dans ses idées ou écrit sur le moment. Une ligne par
/// idée, autant de cases qu'on veut. Rend les idées réalisées ; aucune : la tâche est faite sans idée.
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
  late final cochees = {
    for (final i in t.suggestions)
      if (t.themesOn(jour).contains(i['texte'])) '${i['texte']}',
  };
  // Écrites ici, au moment de cocher : elles n'entrent dans la tâche qu'une fois validées.
  final neuves = <String>[];
  final champ = TextEditingController();
  String? depliee;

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

  Set<String> get choix => {...cochees, ?ecrite};

  /// Une idée de plus dans la liste, déjà cochée ; le champ se vide pour la suivante.
  void ajouter() {
    final texte = ecrite;
    if (texte == null) return;
    setState(() {
      if (t.ideeDite(texte) == null && !neuves.contains(texte)) neuves.insert(0, texte);
      cochees.add(texte);
      champ.clear();
    });
  }

  void valider() {
    final faites = choix;
    if (faites.isEmpty) return;
    var neuf = false;
    for (final x in faites) {
      if (t.ajouterIdee(x)) neuf = true;
    }
    if (neuf) store.touch(t);
    Navigator.pop(context, faites);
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

  /// Ce qu'on a fait n'était pas dans la liste : on l'écrit, une idée après l'autre.
  Widget nouvelle() {
    final deja = t.ideeDite(champ.text);
    return TextField(
      controller: champ,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}),
      // Le clavier reste ouvert pour la suivante ; sur un champ vide, il se ferme.
      onEditingComplete: () =>
          champ.text.trim().isEmpty ? FocusManager.instance.primaryFocus?.unfocus() : ajouter(),
      decoration: InputDecoration(
        hintText: 'Idée nouvelle',
        errorText: deja?['etat'] != 'faite'
            ? null
            : deja?['realiseeLe'] == null
            ? 'Cette idée est dans tes archives'
            : 'Cette idée est déjà faite',
        prefixIcon: const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 22),
        suffixIcon: ecrite != null
            ? IconButton(
                tooltip: 'En ajouter une autre',
                onPressed: ajouter,
                icon: const Icon(Icons.add_circle_rounded),
              )
            : null,
      ),
    );
  }

  Widget pied() {
    final n = choix.length;
    if (n == 0 && !t.faceCam) {
      return TextButton(
        onPressed: () => Navigator.pop(context, <String>{}),
        child: const Text('Terminer sans idée'),
      );
    }
    final pts = n * store.unitPoints(t);
    return FilledButton(
      onPressed: n == 0 ? null : valider,
      child: Text(
        t.ideesComptent
            ? 'Enregistrer · $pts pt${pts > 1 ? "s" : ""}'
            // Le nombre de gens se demande juste après.
            : 'Continuer · $n idée${n > 1 ? "s" : ""}',
      ),
    );
  }

  Widget liste(BuildContext context) => ListTileTheme.merge(
    horizontalTitleGap: 4,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: avecAnnuler([
        for (final (n, i) in [
          for (final x in neuves) {'texte': x},
          ...t.suggestionsLe(jour).where((i) => !neuves.contains(i['texte'])),
        ].indexed)
          ligne(context, i, n),
      ]),
    ),
  );

  /// Une idée, une ligne. Ce qu'elle dit de plus se déplie au bout.
  Widget ligne(BuildContext context, Map<String, dynamic> i, int n) {
    final texte = '${i['texte']}', ouverte = depliee == texte;
    final neuve = neuves.contains(texte);
    return Column(
      key: ValueKey(texte),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          visualDensity: VisualDensity.compact,
          title: SujetIdee(i, t, lignes: ouverte ? null : 1),
          value: cochees.contains(texte),
          // Écrite à l'instant, elle n'est pas encore dans la liste : la décocher suffit.
          secondary: neuve
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (texte.length > 34 || trameDite(i).isNotEmpty)
                      SizedBox(
                        width: 32,
                        child: IconButton(
                          tooltip: ouverte ? 'Replier' : 'Lire en entier',
                          onPressed: () => setState(() => depliee = ouverte ? null : texte),
                          icon: Icon(
                            ouverte ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                            size: 22,
                            color: Pal.of(context).sub,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    SizedBox(
                      width: 38,
                      child: BoutonRanger(() {
                        cochees.remove(texte);
                        ranger(t, i, n);
                      }),
                    ),
                  ],
                ),
          onChanged: (v) => setState(() => v == true ? cochees.add(texte) : cochees.remove(texte)),
        ),
        if (ouverte) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 4, 10), child: Fiche(t, idea: i)),
      ],
    );
  }
}

/// Le sujet d'une idée, avec l'icône de sa catégorie quand la tâche ne la dit pas déjà.
class SujetIdee extends StatelessWidget {
  final Map<String, dynamic> idee;
  final Task tache;
  final TextStyle style;
  final int? lignes;
  const SujetIdee(this.idee, this.tache, {this.style = const TextStyle(fontSize: 14), this.lignes, super.key});
  @override
  Widget build(BuildContext context) {
    final k = iconeIdee(idee, tache);
    final texte = Text(
      sujet(idee),
      style: style,
      maxLines: lignes,
      overflow: lignes == null ? null : TextOverflow.ellipsis,
    );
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
