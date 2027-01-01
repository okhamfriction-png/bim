// La trame d'une face cam : toujours une thèse et une antithèse, puis ce que Marouane en pense.
//
// C'est lui qui l'écrit ; l'appli donne les cases et dit ce qui manque. Elle est gardée sur l'idée :
// `trame` : {case: texte}, un point par ligne pour les listes à puces.
// Mêmes cases au bureau (bureau/src/lib/trame.js).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'file_idees.dart';
import 'genres_idees.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'ui.dart';

class CaseTrame {
  final String cle, nom, aide;
  final IconData icone;
  final Color couleur;
  final bool puces, siBesoin;
  const CaseTrame(this.cle, this.nom, this.aide, this.icone, this.couleur,
      {this.puces = false, this.siBesoin = false});
}

const casesTrame = [
  CaseTrame('besoin', 'Besoin primaire', 'Ce qui compte vraiment dans ce sujet',
      Icons.favorite_rounded, Color(0xFFEC4899)),
  CaseTrame('question', 'Question', 'La question que tu poses', Icons.help_rounded, Color(0xFF3B82F6)),
  CaseTrame('hook', 'Hook', 'Ta première phrase', Icons.bolt_rounded, Color(0xFFF59E0B)),
  CaseTrame('four', 'Le chat dans le four', 'Le mystère que tu laisses ouvert', Icons.pets_rounded,
      Color(0xFFF97316)),
  CaseTrame('these', 'Thèse', 'Un argument pour', Icons.thumb_up_rounded, Color(0xFF22C55E), puces: true),
  CaseTrame('antithese', 'Antithèse', 'Un argument contre', Icons.thumb_down_rounded, Color(0xFFEF4444),
      puces: true),
  CaseTrame('conclusion', 'Ma conclusion', 'Ce que tu en penses', Icons.flag_rounded, Color(0xFF8B5CF6)),
  CaseTrame('perso', 'Perso, si besoin', 'Ce que tu as vécu', Icons.person_rounded, Color(0xFF64748B),
      puces: true, siBesoin: true),
];

/// Cette idée se dit-elle face caméra ?
bool aTrame(Map<String, dynamic> i, Task t) => genreIdee(i, t) == 'face';

Map<String, String> trameDe(Map<String, dynamic> i) => {
  for (final c in casesTrame)
    if ((i['trame'] is Map ? '${i['trame'][c.cle] ?? ''}'.trim() : '') case final x when x.isNotEmpty) c.cle: x,
};

/// Ce qu'il reste à écrire, dans l'ordre.
List<CaseTrame> resteTrame(Map<String, dynamic> i) {
  final ecrit = trameDe(i);
  return [
    for (final c in casesTrame)
      if (!c.siBesoin && !ecrit.containsKey(c.cle)) c,
  ];
}

/// « Trame 3/7 », « Trame prête » ; rien tant qu'elle n'est pas commencée.
String trameDite(Map<String, dynamic> i) {
  if (trameDe(i).isEmpty) return '';
  final total = casesTrame.where((c) => !c.siBesoin).length, reste = resteTrame(i).length;
  return reste == 0 ? 'Trame prête' : 'Trame ${total - reste}/$total';
}

/// Écrit la trame d'une idée. Une case vidée s'en va.
void poserTrame(Task t, String texte, Map<String, String> trame) {
  final ecrit = {
    for (final c in casesTrame)
      if ((trame[c.cle] ?? '').split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n')
          case final x when x.isNotEmpty)
        c.cle: x,
  };
  t.meta['idees'] = [
    for (final i in t.idees)
      if (i['texte'] != texte) i else {...i, 'trame': ecrit}..removeWhere((k, _) => k == 'trame' && ecrit.isEmpty),
  ];
  store.touch(t);
}

Widget _titre(BuildContext context, CaseTrame c) => Row(children: [
  Icon(c.icone, size: 17, color: c.couleur),
  const SizedBox(width: 7),
  Text(c.nom, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Pal.of(context).sub)),
]);

/// Une case vide ne doit pas se confondre avec une case écrite.
TextStyle _aide(BuildContext context) => TextStyle(color: Pal.of(context).sub.withValues(alpha: .7));

/// La trame telle qu'elle se relit avant de filmer : ce qui est écrit, puis ce qui manque.
class TrameLue extends StatelessWidget {
  final Task tache;
  final Map<String, dynamic> idee;
  const TrameLue(this.tache, this.idee, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final ecrit = trameDe(idee), reste = resteTrame(idee);
    final style = TextStyle(fontSize: 15, height: 1.4, color: p.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in casesTrame)
          if (ecrit[c.cle] case final x?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _titre(context, c),
                  const SizedBox(height: 4),
                  if (!c.puces)
                    Text(x, style: style)
                  else
                    for (final l in x.split('\n'))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('•  ', style: style.copyWith(color: c.couleur, fontWeight: FontWeight.w900)),
                            Expanded(child: Text(l, style: style)),
                          ],
                        ),
                      ),
                ],
              ),
            ),
        if (ecrit.isNotEmpty && reste.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Il manque : ${reste.map((c) => c.nom.toLowerCase()).join(', ')}',
                style: TextStyle(fontSize: 13, color: p.sub)),
          ),
        if (idee['etat'] != 'faite')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: () => ecrireTrame(context, tache, '${idee['texte']}'),
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: Text(ecrit.isEmpty ? 'Écrire la trame' : reste.isEmpty ? 'Modifier la trame' : 'Continuer la trame'),
            ),
          ),
      ],
    );
  }
}

Future<void> ecrireTrame(BuildContext context, Task t, String texte) =>
    sheet<void>(context, TrameEcrite(t, texte));

/// Ses cases, à remplir. Fermer la fiche garde ce qui est écrit, quelle que soit la façon de la fermer.
class TrameEcrite extends StatefulWidget {
  final Task tache;
  final String texte;
  const TrameEcrite(this.tache, this.texte, {super.key});
  @override
  State<TrameEcrite> createState() => _TrameEcriteState();
}

class _TrameEcriteState extends State<TrameEcrite> {
  // Une synchro peut remplacer la tâche pendant qu'on écrit : on retrouve la sienne par son identifiant.
  Task get tache => store.tasks.where((t) => t.id == widget.tache.id).firstOrNull ?? widget.tache;
  late Map<String, String> garde = trameDe(widget.tache.ideeDe(widget.texte));
  late final valeurs = {...garde};
  late final AppLifecycleListener vie;

  @override
  void initState() {
    super.initState();
    vie = AppLifecycleListener(onHide: garder);
  }

  @override
  void dispose() {
    vie.dispose();
    super.dispose();
  }

  void garder() {
    final neuf = {for (final e in valeurs.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()};
    if (neuf.length == garde.length && neuf.entries.every((e) => garde[e.key] == e.value)) return;
    garde = neuf;
    poserTrame(tache, widget.texte, neuf);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return PopScope(
      onPopInvokedWithResult: (parti, _) {
        if (parti) garder();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(sujet(widget.tache.ideeDe(widget.texte)),
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: p.ink)),
                ),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final c in casesTrame) ...[
            _titre(context, c),
            const SizedBox(height: 6),
            if (c.puces)
              PucesEcrites(
                valeurs[c.cle] ?? '',
                aide: c.aide,
                couleur: c.couleur,
                onChanged: (x) => valeurs[c.cle] = x,
              )
            else
              TextFormField(
                key: ValueKey(c.cle),
                initialValue: valeurs[c.cle],
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (x) => valeurs[c.cle] = x,
                decoration: InputDecoration(hintText: c.aide, hintStyle: _aide(context), isDense: true),
              ),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.pop(context);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }
}

/// Une liste à puces : un champ par point, et toujours un de libre à la fin.
class PucesEcrites extends StatefulWidget {
  final String depart, aide;
  final Color couleur;
  final ValueChanged<String> onChanged;
  const PucesEcrites(this.depart, {required this.aide, required this.couleur, required this.onChanged, super.key});
  @override
  State<PucesEcrites> createState() => _PucesEcritesState();
}

class _PucesEcritesState extends State<PucesEcrites> {
  late final List<(TextEditingController, FocusNode)> lignes = [
    for (final l in [...widget.depart.split('\n').where((l) => l.isNotEmpty), ''])
      (TextEditingController(text: l), FocusNode()),
  ];

  @override
  void dispose() {
    for (final (c, f) in lignes) {
      c.dispose();
      f.dispose();
    }
    super.dispose();
  }

  void change() {
    if (lignes.last.$1.text.trim().isNotEmpty) {
      setState(() => lignes.add((TextEditingController(), FocusNode())));
    }
    widget.onChanged(lignes.map((l) => l.$1.text.trim()).where((l) => l.isNotEmpty).join('\n'));
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final (n, (champ, focus)) in lignes.indexed)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: TextField(
          controller: champ,
          focusNode: focus,
          minLines: 1,
          maxLines: 4,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => change(),
          // « Suivant » va au point d'après ; sur la ligne libre, il passe à la case suivante.
          onEditingComplete: () =>
              n + 1 < lignes.length ? lignes[n + 1].$2.requestFocus() : FocusScope.of(context).nextFocus(),
          decoration: InputDecoration(
            isDense: true,
            hintText: widget.aide,
            hintStyle: _aide(context),
            prefixIcon: Icon(Icons.circle, size: 8, color: widget.couleur),
            prefixIconConstraints: const BoxConstraints(minWidth: 30),
          ),
        ),
      ),
  ]);
}
