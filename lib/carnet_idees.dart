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
  int volet = 0;
  bool get archives => volet != 0;
  int? filtrePrio;
  void modifier(Task t, Map<String, dynamic> i, int? niveau) {
    filtrer(() {
      if (niveau == null) {
        t.jeterIdee(i['texte']);
      } else {
        t.remettreIdee({...i, 'priorite': niveau}..remove('ordreIdee'));
      }
      store.touch(t);
    });
  }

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
    if (!archives) {
      final rang = {for (final (n, x) in l.indexed) x: n};
      return l..sort((a, b) {
        final c = scoreIdee(a.$2).compareTo(scoreIdee(b.$2));
        return c == 0 ? rang[a]!.compareTo(rang[b]!) : c;
      });
    }
    // La dernière archivée d'abord.
    String quand((Task, Map<String, dynamic>) x) =>
        '${x.$2['corbeilleLe'] ?? x.$2['realiseeLe'] ?? x.$2['rangeeLe'] ?? ''}';
    final rang = {for (final (n, x) in l.indexed) x: n};
    return l..sort((a, b) {
      final c = quand(b).compareTo(quand(a));
      return c == 0 ? rang[a]! - rang[b]! : c;
    });
  }

  bool garde((Task, Map<String, dynamic>) x) {
    final g = genreIdee(x.$2, x.$1);
    return format == null ||
        (genre != null ? g == genre : formatsIdees[format]!.$3.contains(g));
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
      volet = 0;
      filtrePrio = null;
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
      Scrollable.ensureVisible(
        c,
        alignment: .4,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> ajouter() async {
    final carnets = carnetsIdees();
    final de =
        carnets.where((t) => genreDe(t) == 'youtube').firstOrNull ??
        carnets.where((t) => genreDe(t) != null).firstOrNull ??
        carnets.first;
    final r = await sheet<(Task, String)>(
      context,
      NouvelleIdee(de, genre: genre ?? (format == 'short' ? null : format)),
    );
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
      final idees = toutes(false), passees = toutes(true);
      final rangees = passees.where((x) => !enCorbeille(x.$2)).toList();
      final corbeille = passees.where((x) => enCorbeille(x.$2)).toList();
      final toute = volet == 2
          ? corbeille
          : archives
          ? rangees
          : idees;
      final vues = toute.where(garde).toList();
      final l = vues
          .where(
            (x) =>
                archives ||
                filtrePrio == null ||
                prioriteIdee(x.$2) == filtrePrio,
          )
          .toList();
      int nombre(Iterable<String> genres) =>
          toute.where((x) => genres.contains(genreIdee(x.$2, x.$1))).length;
      // Archiver la dernière d'une sorte ne fait pas bouger les filtres : la liste reste sous le doigt.
      final connues = {
        for (final (t, i) in [...idees, ...passees]) genreIdee(i, t),
      };
      final sortes = formatsIdees['short']!.$3.where(connues.contains).toList();
      return SizedBox(
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.lightbulb_rounded,
                  color: Color(0xFFE9A217),
                  size: 28,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Boîte à idées',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                if (carnetsIdees().isNotEmpty)
                  AddPlus('Ajouter une idée', const Color(0xFFE9A217), ajouter),
                IconButton(
                  tooltip: 'Fermer',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            SegmentedButton<int>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 2),
                ),
                textStyle: WidgetStatePropertyAll(
                  TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              segments: [
                ButtonSegment(value: 0, label: Text('Idées ${idees.length}')),
                ButtonSegment(
                  value: 1,
                  label: Text('Archives ${rangees.length}'),
                ),
                ButtonSegment(
                  value: 2,
                  label: Text('Corbeille ${corbeille.length}'),
                ),
              ],
              selected: {volet},
              onSelectionChanged: (v) => filtrer(() {
                volet = v.first;
                filtrePrio = null;
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Filtre(
                  'Tout',
                  Icons.apps_rounded,
                  p.ink,
                  toute.length,
                  format == null,
                  () => filtrer(() => format = genre = null),
                ),
                for (final MapEntry(:key, value: (nom, look, genres))
                    in formatsIdees.entries)
                  _Filtre(
                    nom,
                    lookIcon(look),
                    lookColor(look),
                    nombre(genres),
                    format == key,
                    () => filtrer(() {
                      format = key;
                      genre = null;
                    }),
                  ),
              ],
            ),
            if (format == 'short' && sortes.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Sorte(
                      'Tous',
                      null,
                      null,
                      genre == null,
                      () => filtrer(() => genre = null),
                    ),
                    for (final g in sortes)
                      _Sorte(
                        genresIdee[g]!.$1,
                        genresIdee[g]!.$2,
                        nombre([g]),
                        genre == g,
                        () => filtrer(() => genre = g),
                      ),
                  ],
                ),
              ),
            if (!archives)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    for (final j in [0, 1, 2, 3, 4])
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final k = j;
                            return TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: filtrePrio == k ? p.ink : null,
                                foregroundColor: filtrePrio == k
                                    ? p.card
                                    : p.ink,
                              ),
                              onPressed: () => filtrer(
                                () => filtrePrio = filtrePrio == k ? null : k,
                              ),
                              child: Text(
                                'P$k · ${vues.where((x) => prioriteIdee(x.$2) == k).length}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                // Un filtre ouvre sa liste par le haut.
                key: ValueKey((volet, format, genre, filtrePrio)),
                child: ListTileTheme.merge(
                  horizontalTitleGap: 11,
                  minLeadingWidth: 0,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...avecAnnuler([
                        for (final (n, (t, i)) in l.indexed)
                          ligne(context, t, i, n),
                      ]),
                      if (l.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            volet == 2
                                ? 'Corbeille vide'
                                : archives
                                ? 'Aucune idée archivée'
                                : 'Aucune idée ici',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: p.sub),
                          ),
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
        leading: !archives
            ? Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const [
                    Color(0xffffd6d6),
                    Color(0xffffe2bf),
                    Color(0xffdae7ff),
                    Color(0xffe6def6),
                    Color(0xffe1e4e9),
                  ][prioriteIdee(i)],
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  'P${prioriteIdee(i)}',
                  style: const TextStyle(
                    color: Color(0xff202634),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            : dite
            ? null
            : TypeDot(g == null ? lookOf(t) : genresIdee[g]!.$2, size: 28),
        title: Text(
          sujet(i),
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        subtitle: sousIdee(context, i, t),
        trailing: BoutonRanger(() => ranger(t, i, n), archivee: archives),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!archives)
            Row(
              children: [
                for (final k in [0, 1, 2, 3, 4])
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => modifier(t, i, k),
                      child: Text(
                        'P$k',
                        style: TextStyle(
                          fontWeight: prioriteIdee(i) == k
                              ? FontWeight.w900
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          if (volet != 2)
            TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Mettre à la corbeille'),
              onPressed: () => modifier(t, i, null),
            )
          else
            Text(
              i['realiseeLe'] != null
                  ? 'Réalisée le ${i['realiseeLe']}'
                  : 'Écartée le ${i['corbeilleLe']}',
            ),
          Fiche(t, idea: i),
          if (!archives)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
              child: GenresIdee(
                g,
                (x) => montrer(changerGenre(texte, x, t), texte, x),
              ),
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
  const _Filtre(
    this.nom,
    this.icone,
    this.couleur,
    this.n,
    this.choisi,
    this.onTap,
  );
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final encre = !choisi
        ? couleur
        : couleur.computeLuminance() > .5
        ? Colors.black
        : Colors.white;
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
            child: Column(
              children: [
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
                      child: Row(
                        children: [
                          Icon(icone, size: 21, color: encre),
                          const SizedBox(width: 5),
                          Text(
                            '$n',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: choisi ? encre : p.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    nom,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: choisi ? FontWeight.w900 : FontWeight.w600,
                      color: choisi ? p.ink : p.sub,
                    ),
                  ),
                ),
              ],
            ),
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (look != null) ...[
                Icon(lookIcon(look!), size: 16, color: c),
                const SizedBox(width: 5),
              ],
              Text(
                n == null ? nom : '$nom $n',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: choisi ? FontWeight.w900 : FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ],
          ),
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
      final faite =
          carnetPour(g, widget.de).ideeDite(texte)?['etat'] == 'faite';
      setState(
        () => erreur = faite ? 'Déjà dans tes archives' : 'Déjà dans tes idées',
      );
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
            const Icon(
              Icons.lightbulb_rounded,
              color: Color(0xFFE9A217),
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Idée de vidéo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: p.ink,
                ),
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
          decoration: InputDecoration(
            hintText: 'Écris ton idée ici',
            errorText: erreur,
          ),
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
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: ajouter, child: const Text('Ajouter')),
      ],
    );
  }
}
