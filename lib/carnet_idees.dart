// Toutes les idées de vidéo, au même endroit : où va la vidéo (Short, Story, Micro-trottoir, YouTube), puis, pour un
// short, de quelle sorte. Chacune s'archive d'un appui, au bout de sa ligne.
// Comme Idees.svelte au bureau.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ajout.dart';
import 'fiche.dart';
import 'icones.dart';
import 'idees.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'tout.dart';
import 'trame.dart';
import 'types.dart';
import 'ui.dart';

class CarnetIdees extends StatefulWidget {
  const CarnetIdees({super.key});
  @override
  State<CarnetIdees> createState() => _CarnetIdeesState();
}

class _CarnetIdeesState extends State<CarnetIdees> with RangeeIci {
  bool archives = false;

  /// Le filtre (`formatsIdees`), puis sa précision (`genresIdee`) ; rien, c'est tout.
  String? format, genre;

  // La dernière idée rangée : l'écran y va, et elle s'éclaire un instant.
  (String, String)? posee;
  final la = GlobalKey();

  List<(Task, Map<String, dynamic>)> toutes(bool archives) {
    final l = [
      for (final t in carnetsIdees())
        for (final i in archives ? t.archivees : t.suggestions) (t, i),
    ];
    if (!archives) return l;
    // La dernière archivée d'abord.
    String quand((Task, Map<String, dynamic>) x) => '${x.$2['realiseeLe'] ?? x.$2['rangeeLe'] ?? ''}';
    final rang = {for (final (n, x) in l.indexed) x: n};
    return l..sort((a, b) {
      final c = quand(b).compareTo(quand(a));
      return c == 0 ? rang[a]! - rang[b]! : c;
    });
  }

  bool garde((Task, Map<String, dynamic>) x) {
    final g = genreIdee(x.$2, x.$1);
    return format == null || (genre != null ? g == genre : formatsIdees[format]!.$3.contains(g));
  }

  void filtrer(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      oublierRangee();
      posee = null;
    });
  }

  void montrer(Task t, String texte, String g) {
    setState(() {
      oublierRangee();
      archives = false;
      posee = (t.id, texte);
      // Elle a changé de place : le filtre la suit.
      if (!garde((t, t.ideeDe(texte)))) {
        format = formatDe(g);
        genre = null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = la.currentContext;
      if (c == null || !c.mounted) return;
      Scrollable.ensureVisible(c,
          alignment: .4, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    });
  }

  Future<void> ajouter() async {
    final carnets = carnetsIdees();
    final de = carnets.where((t) => genreDe(t) == 'youtube').firstOrNull ??
        carnets.where((t) => genreDe(t) != null).firstOrNull ??
        carnets.first;
    final r = await sheet<(Task, String)>(
        context, NouvelleIdee(de, genre: genre ?? (format == 'short' ? null : format)));
    if (r == null || !mounted) return;
    final (t, texte) = r;
    final g = genreIdee(t.ideeDe(texte), t)!;
    montrer(t, texte, g);
    // Une face cam a toujours sa trame : elle s'ouvre tout de suite, et se ferme d'un appui.
    if (g == 'face') await ecrireTrame(context, t, texte);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final p = Pal.of(context);
      final idees = toutes(false), rangees = toutes(true);
      final toute = archives ? rangees : idees;
      final l = toute.where(garde).toList();
      int nombre(Iterable<String> genres) =>
          toute.where((x) => genres.contains(genreIdee(x.$2, x.$1))).length;
      // Archiver la dernière d'une sorte ne fait pas bouger les filtres : la liste reste sous le doigt.
      final connues = {for (final (t, i) in [...idees, ...rangees]) genreIdee(i, t)};
      final sortes = formatsIdees['short']!.$3.where(connues.contains).toList();
      return SizedBox(
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.lightbulb_rounded, color: Color(0xFFE9A217), size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      segments: [
                        ButtonSegment(value: false, label: Text('Idées ${idees.length}')),
                        ButtonSegment(value: true, label: Text('Archives ${rangees.length}')),
                      ],
                      selected: {archives},
                      onSelectionChanged: (v) => filtrer(() => archives = v.first),
                    ),
                  ),
                ),
              ),
              if (carnetsIdees().isNotEmpty) AddPlus('Ajouter une idée', const Color(0xFFE9A217), ajouter),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _Filtre('Tout', Icons.apps_rounded, p.ink, toute.length, format == null,
                  () => filtrer(() => format = genre = null)),
              for (final MapEntry(:key, value: (nom, look, genres)) in formatsIdees.entries)
                _Filtre(nom, lookIcon(look), lookColor(look), nombre(genres), format == key,
                    () => filtrer(() {
                          format = key;
                          genre = null;
                        })),
            ]),
            if (format == 'short' && sortes.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  _Sorte('Tous', null, null, genre == null, () => filtrer(() => genre = null)),
                  for (final g in sortes)
                    _Sorte(genresIdee[g]!.$1, genresIdee[g]!.$2, nombre([g]), genre == g,
                        () => filtrer(() => genre = g)),
                ]),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                // Un filtre ouvre sa liste par le haut.
                key: ValueKey((archives, format, genre)),
                child: ListTileTheme.merge(
                  horizontalTitleGap: 11,
                  minLeadingWidth: 0,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...avecAnnuler([for (final (n, (t, i)) in l.indexed) ligne(context, t, i, n)]),
                      if (l.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(archives ? 'Aucune idée archivée' : 'Aucune idée ici',
                              textAlign: TextAlign.center, style: TextStyle(color: p.sub)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget ligne(BuildContext context, Task t, Map<String, dynamic> i, int n) {
    final texte = '${i['texte']}', g = genreIdee(i, t);
    final ici = posee == (t.id, texte);
    // Le filtre dit déjà la catégorie : pas de redite.
    final dite = format != null && (format != 'short' || genre != null);
    return Eclair(
      key: ici ? la : ValueKey((t.id, texte)),
      actif: ici,
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: dite ? null : TypeDot(g == null ? lookOf(t) : genresIdee[g]!.$2, size: 28),
        title: Text(sujet(i), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
        subtitle: sousIdee(context, i, t),
        trailing: BoutonRanger(() => ranger(t, i, n), archivee: archives),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Fiche(t, idea: i),
          if (!archives)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
              child: GenresIdee(g, (x) => montrer(changerGenre(texte, x, t), texte, x)),
            ),
        ],
      ),
    );
  }
}

/// Un filtre : l'icône, le nombre d'idées, et le nom dessous.
class _Filtre extends StatelessWidget {
  final String nom;
  final IconData icone;
  final Color couleur;
  final int n;
  final bool choisi;
  final VoidCallback onTap;
  const _Filtre(this.nom, this.icone, this.couleur, this.n, this.choisi, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final encre = !choisi ? couleur : couleur.computeLuminance() > .5 ? Colors.black : Colors.white;
    return Expanded(
      child: Semantics(
        button: true,
        selected: choisi,
        label: '$nom, $n',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: choisi ? couleur : couleur.withValues(alpha: .13),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(children: [
                      Icon(icone, size: 21, color: encre),
                      const SizedBox(width: 5),
                      Text('$n',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w900, color: choisi ? encre : p.ink)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(nom,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: choisi ? FontWeight.w900 : FontWeight.w600,
                        color: choisi ? p.ink : p.sub)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Le second filtre : de quelle sorte de short il s'agit.
class _Sorte extends StatelessWidget {
  final String nom;
  final String? look;
  final int? n;
  final bool choisi;
  final VoidCallback onTap;
  const _Sorte(this.nom, this.look, this.n, this.choisi, this.onTap);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = look == null ? p.ink : lookColor(look!);
    return Semantics(
      button: true,
      selected: choisi,
      label: n == null ? nom : '$nom, $n',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: choisi ? c.withValues(alpha: .2) : Colors.transparent,
            border: Border.all(color: choisi ? c : p.line, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (look != null) ...[Icon(lookIcon(look!), size: 16, color: c), const SizedBox(width: 5)],
            Text(n == null ? nom : '$nom $n',
                style: TextStyle(
                    fontSize: 13, fontWeight: choisi ? FontWeight.w900 : FontWeight.w700, color: p.ink)),
          ]),
        ),
      ),
    );
  }
}

/// Une idée de vidéo : ce qu'elle est, et sa catégorie, qui la range au bon endroit.
class NouvelleIdee extends StatefulWidget {
  final Task de;

  /// Celle du filtre ouvert, s'il y en a un ; sinon c'est à lui de dire laquelle.
  final String? genre;
  const NouvelleIdee(this.de, {this.genre, super.key});
  @override
  State<NouvelleIdee> createState() => _NouvelleIdeeState();
}

class _NouvelleIdeeState extends State<NouvelleIdee> {
  final champ = TextEditingController(), focus = FocusNode();
  late String? genre = widget.genre;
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
      final faite = carnetPour(g, widget.de).ideeDite(texte)?['etat'] == 'faite';
      setState(() => erreur = faite ? 'Déjà dans tes archives' : 'Déjà dans tes idées');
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
