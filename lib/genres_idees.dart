// Une idée de vidéo a sa catégorie : un vlog, un défi, une face cam, une story…
//
// Elle s'écrit sur l'idée (`genre`, dans `meta.idees`) et dit aussi où l'idée se range : dans la tâche de
// contenu qui en parle (une story va dans « Story + prospects »), là où elle sera proposée le jour venu.
// Sans tâche à elle (un vlog, une face cam), elle va chez YouTube, avec son icône.
// Mêmes règles au bureau (bureau/src/lib/genres.js).
import 'dart:ui' show VoidCallback;
import 'file_idees.dart';
import 'models.dart';
import 'store.dart';
import 'themes.dart';
import 'types.dart';

/// (nom, sujet de son icône), dans l'ordre où elles se proposent.
const genresIdee = <String, (String, String)>{
  'vlog': ('Vlog', 'vlog'),
  'defi': ('Défi', 'defi'),
  'face': ('Face cam', 'face'),
  'story': ('Story', 'story'),
  'micro': ('Micro', 'micro'),
  'impro': ('Impro', 'theatre'),
  'maxime': ('Maxime', 'maxime'),
  'youtube': ('YouTube', 'youtube'),
};

/// Les filtres de l'écran des idées : (nom, sujet de son icône, ses catégories). Un short en a plusieurs, qui se
/// filtrent à leur tour.
const formatsIdees = <String, (String, String, List<String>)>{
  'short': ('Short', 'short', ['face', 'defi', 'impro', 'vlog', 'maxime']),
  'story': ('Story', 'story', ['story']),
  'micro': ('Micro-trottoir', 'micro', ['micro']),
  'youtube': ('YouTube', 'youtube', ['youtube']),
};

/// Le filtre où se trouve une catégorie.
String formatDe(String genre) =>
    formatsIdees.entries.firstWhere((e) => e.value.$3.contains(genre)).key;

/// Les tâches qui portent des idées, la plus importante d'abord.
List<Task> carnetsIdees() => [
  for (final t in store.tasks)
    if (!t.deleted &&
        t.meta['apercuIdees'] != true &&
        (t.idees.isNotEmpty || (t.meta['formatIdees'] != null && (t.repeats || t.open))))
      t,
]..sort((a, b) => a.prio == b.prio ? a.rank.compareTo(b.rank) : a.prio.compareTo(b.prio));

/// La catégorie dont parle une tâche ; null pour un montage, qui les prend toutes.
String? genreDe(Task t) {
  final k = lookOf(t);
  return genresIdee.entries.where((e) => e.value.$2 == k).firstOrNull?.key;
}

/// Celle d'une idée : la sienne, sinon celle de sa tâche.
String? genreIdee(Map<String, dynamic> i, Task t) =>
    genresIdee.containsKey(i['genre']) ? i['genre'] : genreDe(t);

/// L'icône à mettre devant une idée : rien quand sa tâche le dit déjà.
String? iconeIdee(Map<String, dynamic> i, Task t) {
  final g = genreIdee(i, t);
  return g == null || g == genreDe(t) ? null : genresIdee[g]!.$2;
}

Task? _carnet(String genre) {
  final l = [
    for (final t in store.tasks)
      if (t.open &&
          !t.fromPublier &&
          t.cat == 'Contenu' &&
          t.meta['apercuIdees'] != true &&
          (t.repeats || t.idees.isNotEmpty || t.meta['formatIdees'] != null) &&
          genreDe(t) == genre)
        t,
  ]..sort((a, b) => a.prio == b.prio ? a.rank.compareTo(b.rank) : a.prio.compareTo(b.prio));
  return l.firstOrNull;
}

/// La tâche où se range une idée de cette catégorie, écrite dans `de`.
Task carnetPour(String genre, Task de) {
  final sien = genreDe(de);
  if (sien == null || sien == genre) return de;
  return _carnet(genre) ?? (sien == 'youtube' ? de : _carnet('youtube') ?? de);
}

/// Note une idée nouvelle là où elle va ; null si elle est vide ou s'y trouve déjà.
Task? noterIdee(String texte, String genre, Task de) {
  final t = carnetPour(genre, de);
  if (t.ideeDite(texte) != null || !t.ajouterIdee(ideePropre(texte), genre: genre)) return null;
  store.touch(t);
  return t;
}

/// Change la catégorie d'une idée et rend la tâche où elle se trouve ensuite. Prévue un jour, elle reste
/// dans la sienne : ce jour-là compte sur elle.
Task changerGenre(String texte, String genre, Task de) {
  final t = carnetPour(genre, de), idee = {...de.ideeDe(texte), 'genre': genre};
  final reste = t == de ||
      de.themesOn(DateTime.now()).contains(texte) ||
      de.themePrevu(texte) != null ||
      t.ideeDite(texte) != null;
  de.meta['idees'] = [
    for (final i in de.idees)
      if (i['texte'] != texte) i else if (reste) idee,
  ];
  store.touch(de);
  if (reste) return de;
  t.meta['idees'] = [...t.idees, idee];
  store.touch(t);
  return t;
}

/// Met une idée de côté, ou la ressort des archives ; rend de quoi revenir.
VoidCallback rangerIdee(Task t, Map<String, dynamic> i) {
  final avant = t.ideeDe('${i['texte']}');
  avant['etat'] == 'faite' ? t.restaurerIdee(avant['texte']) : t.archiverIdee(avant['texte']);
  store.touch(t);
  return () {
    final ici = store.tasks.where((x) => x.id == t.id).firstOrNull ?? t;
    ici.remettreIdee(avant);
    store.touch(ici);
  };
}
