// Les types de tâche de l'ordre du jour : une icône, une couleur, et ce qu'on voit quand on
// déplie la tâche. Les types de points (`kinds`, dans models.dart) servent au score du sprint
// et vivent à part : ici on ne décrit que ce qui se lit d'un coup d'œil.
import 'package:flutter/material.dart';

import 'models.dart';

/// (libellé, icône, couleur). Des couleurs bien distinctes, les mêmes partout dans l'appli.
const taskTypes = <String, (String, IconData, Color)>{
  'video': ('Vidéo', Icons.movie_creation_rounded, Color(0xFF8B5CF6)),
  'micro': ('Micro-trottoir', Icons.record_voice_over_rounded, Color(0xFF0EA5E9)),
  'maxime': ('Maxime de rue', Icons.signpost_rounded, Color(0xFFF59E0B)),
  'theatre': ('Théâtre', Icons.theater_comedy_rounded, Color(0xFFD946EF)),
  'drague': ('Drague de rue', Icons.favorite_rounded, Color(0xFFEC4899)),
  'menage': ('Tâche ménagère', Icons.cleaning_services_rounded, Color(0xFF84CC16)),
  'admin': ('Administratif', Icons.description_rounded, Color(0xFF64748B)),
  'appel': ('Appel', Icons.call_rounded, Color(0xFFEF4444)),
  'rappel': ('Rappel', Icons.notifications_active_rounded, Color(0xFF10B981)),
};

const typeOrder = [
  'appel', 'video', 'micro', 'maxime', 'theatre', 'drague', 'menage', 'admin', 'rappel'
];

/// Ce qu'une tâche compte d'office quand on lui donne ce type : la drague de rue se note en
/// approches, une par personne abordée. Les autres ne comptent que si on le leur demande.
const typeUnits = <String, String>{'drague': 'approches'};

/// Nom court, pour les pastilles côte à côte sous le champ d'ajout.
const typeShorts = <String, String>{
  'video': 'Vidéo',
  'micro': 'Micro',
  'maxime': 'Maxime',
  'theatre': 'Théâtre',
  'drague': 'Drague',
  'menage': 'Ménage',
  'admin': 'Admin',
  'appel': 'Appel',
  'rappel': 'Rappel',
};
String typeShort(String k) => typeShorts[k] ?? 'Admin';

/// Les genres des rappels et des événements de l'agenda : de quoi il s'agit, d'un coup d'œil.
/// Nom, nom court, icône, couleur. « perso » est celui d'un rappel qui n'en porte pas ; un
/// événement sans genre n'en a pas. Mêmes clés, mêmes couleurs qu'au bureau (types.js).
const reminderGenres = <String, (String, String, IconData, Color)>{
  'appel': ('Appel', 'Appel', Icons.call_rounded, Color(0xFFF97316)),
  'spectacle': ('Spectacle', 'Spectacle', Icons.theater_comedy_rounded, Color(0xFFA855F7)),
  'repet': ('Répétition', 'Répét', Icons.groups_rounded, Color(0xFFEAB308)),
  'travail': ('Travail', 'Travail', Icons.work_rounded, Color(0xFF3B82F6)),
  'medical': ('Médical', 'Médical', Icons.medical_services_rounded, Color(0xFFEF4444)),
  'enfant': ('Enfant', 'Enfant', Icons.child_care_rounded, Color(0xFFEC4899)),
  'admin': ('Administratif', 'Admin', Icons.description_rounded, Color(0xFF64748B)),
  'perso': ('Perso', 'Perso', Icons.notifications_active_rounded, Color(0xFF10B981)),
};
const genreOrder = ['appel', 'spectacle', 'repet', 'travail', 'medical', 'enfant', 'admin', 'perso'];

/// Les genres d'un événement : les mêmes, sans « perso » (un événement sans genre).
const eventGenreOrder = ['spectacle', 'repet', 'appel', 'travail', 'medical', 'enfant', 'admin'];

/// L'émoji d'un genre : posé en tête du nom d'un événement, il porte son genre jusque dans
/// Google (« 🎭 Spectacle Destiny »), et Bim le relit de là.
const genreEmoji = <String, String>{
  'appel': '📞',
  'spectacle': '🎭',
  'repet': '👥',
  'travail': '💼',
  'medical': '🩺',
  'enfant': '🧒',
  'admin': '📄',
  'perso': '🔔',
};

/// Le genre d'un rappel : (nom, nom court, icône, couleur).
(String, String, IconData, Color) genreOf(Map<String, dynamic>? e) =>
    reminderGenres['${e?['genre'] ?? ''}'] ?? reminderGenres['perso']!;

/// Les mots qui disent le genre d'un événement venu d'ailleurs, sans émoji.
final _guess = <String, RegExp>{
  'spectacle': RegExp(r'(?<![a-zà-ÿ])(spectacle|repr[ée]sentation)', caseSensitive: false),
  'repet': RegExp(r'(?<![a-zà-ÿ])r[ée]p[ée]t', caseSensitive: false),
  'appel': RegExp(r'^(appel|appeler|rappeler|call)(?![a-zà-ÿ])', caseSensitive: false),
  'travail': RegExp(r'(?<![a-zà-ÿ])(entretien|r[ée]union|meeting)', caseSensitive: false),
  'medical': RegExp(
      r'(?<![a-zà-ÿ])(m[ée]decin|docteur|dentiste|kin[ée]|ost[ée]o|ophtalmo|h[ôo]pital|prise de sang|vaccin)',
      caseSensitive: false),
};

/// Le genre d'un événement Google : l'émoji en tête de son nom, sinon deviné de quelques mots.
/// `name` est le nom sans l'émoji ; `mark` dit si l'émoji y était.
({String? genre, String name, bool mark}) eventGenre(String title) {
  final t = title.trim();
  for (final k in eventGenreOrder) {
    final em = genreEmoji[k]!;
    if (t.startsWith(em)) {
      final name = t.substring(em.length).replaceFirst(RegExp('^\uFE0F'), '').trim();
      return (genre: k, name: name.isEmpty ? t : name, mark: true);
    }
  }
  for (final MapEntry(:key, :value) in _guess.entries) {
    if (value.hasMatch(t)) return (genre: key, name: t, mark: false);
  }
  return (genre: null, name: t, mark: false);
}

/// Le nom à donner à un événement : l'émoji de son genre, puis son nom.
String withGenre(String name, String? genre) =>
    genre == null || !genreEmoji.containsKey(genre) ? name : '${genreEmoji[genre]} $name';

/// Un lieu qui est un numéro de téléphone (l'événement d'un appel) plutôt qu'une adresse.
bool isPhone(String s) => RegExp(r'^\+?[0-9][0-9 .()-]{7,}$').hasMatch(s.trim());

/// Les liens qui vont avec : appeler, ouvrir l'adresse dans Google Maps, y aller.
Uri telUri(String tel) => Uri.parse('tel:${tel.replaceAll(RegExp(r'[^0-9+]'), '')}');
Uri mapsUri(String place) =>
    Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(place)}');
Uri routeUri(String place) =>
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(place)}');

String typeName(String k) => taskTypes[k]?.$1 ?? 'Administratif';
IconData typeIcon(String k) => taskTypes[k]?.$2 ?? Icons.description_rounded;
Color typeColor(String k) => taskTypes[k]?.$3 ?? const Color(0xFF64748B);

/// L'icône et la couleur d'une tâche : celles de son type, ou de son format pour une vidéo de
/// Publier (les mêmes que là-bas : YouTube en rouge, short en violet).
(IconData, Color) taskLook(Task t) => switch (t.video['format']) {
      'youtube' => (Icons.smart_display_rounded, const Color(0xFFF03A2E)),
      'short' => (Icons.smartphone_rounded, typeColor('video')),
      _ => (typeIcon(typeOf(t)), typeColor(typeOf(t))),
    };

/// Le type d'une tâche : celui qu'elle porte, sinon celui qu'on devine de son type de points,
/// de son appel ou de sa catégorie (Destiny, c'est le théâtre). Aucune ancienne tâche ne se retrouve sans couleur.
String typeOf(Task t) {
  final k = '${t.meta['type'] ?? ''}';
  if (taskTypes.containsKey(k)) return k;
  if (t.call) return 'appel';
  switch (t.kindOf) {
    case 'rue':
      return 'maxime';
    case 'paris':
    case 'montee':
    case 'short':
      return 'video';
    case 'recap':
    case 'rangement':
      return 'admin';
    case 'echauffement':
      return 'micro';
  }
  if (t.cat == 'Destiny') return 'theatre';
  if (t.cat == 'Contenu') return 'video';
  return 'admin';
}

/// Les champs simples d'une tâche, par type : (clé dans `meta`, libellé, plusieurs lignes).
/// Vidéo, micro-trottoir et maxime n'en ont plus : leurs textes passent par `Texts`, en cartes.
const typeFields = <String, List<(String, String, bool)>>{
  'appel': [
    ('qui', 'Qui', false),
    ('pourquoi', 'Pourquoi', true),
  ],
};

/// Le texte du champ, vide si la tâche ne l'a pas.
String fieldOf(Task t, String key) => '${t.meta[key] ?? ''}'.trim();

/// Les champs remplis d'une tâche, prêts à afficher dans le déroulé.
List<(String, String, bool)> filledFields(Task t) =>
    [for (final f in typeFields[typeOf(t)] ?? const <(String, String, bool)>[])
      if (fieldOf(t, f.$1).isNotEmpty) f];

// ---- Ce qui se dit et ce qui se colle : le script, le hook, la description ----

const _amber = Color(0xFFF59E0B), _blue = Color(0xFF3B82F6), _green = Color(0xFF10B981);

/// Les temps d'un script, par type de tâche : (clé, libellé, icône, couleur). Le dessin est
/// le même partout — un début, un milieu, une fin — seuls les mots changent.
const scriptSchemes = <String, List<(String, String, IconData, Color)>>{
  'video': [
    ('accroche', 'Accroche', Icons.bolt_rounded, _amber),
    ('corps', 'Corps', Icons.notes_rounded, _blue),
    ('chute', 'Chute', Icons.flag_rounded, _green),
  ],
  'micro': [
    ('question', 'Question', Icons.help_rounded, _amber),
    ('relances', 'Relances', Icons.forum_rounded, _blue),
  ],
  'maxime': [
    ('question', 'Question', Icons.help_rounded, _amber),
    ('maxime', 'Maxime', Icons.format_quote_rounded, _blue),
    ('conclusion', 'Conclusion', Icons.flag_rounded, _green),
  ],
};

/// Vrai pour les types qui portent un script, un hook et une description.
bool hasScript(String type) => scriptSchemes.containsKey(type);

/// Vrai pour les types dont le hook est facultatif : la maxime de rue. Son champ ne se
/// propose que si on le demande, et rien ne s'affiche tant qu'il est vide.
bool hookOptional(String type) => type == 'maxime';

/// Ce qu'on attend dans chaque champ écrit à la main.
const fieldHints = <String, String>{
  'accroche': 'La première phrase, celle qui retient',
  'corps': 'Ce que tu racontes',
  'chute': 'La dernière phrase',
  'question': 'La question posée',
  'relances': 'Une relance par ligne',
  'maxime': 'La maxime du jour',
  'conclusion': 'Ce que tu dis pour finir, face caméra',
  'hook': 'Le texte à l\'écran',
  'description': 'La légende à coller sous la vidéo',
  'qui': 'La personne à appeler',
  'pourquoi': 'Ce que tu veux obtenir',
};

List<(String, String, IconData, Color)> schemeOf(String type) =>
    scriptSchemes[type] ?? scriptSchemes['video']!;

/// L'icône et la couleur d'un temps, par sa clé.
(IconData, Color) scriptLook(String key) {
  for (final scheme in scriptSchemes.values) {
    for (final s in scheme) {
      if (s.$1 == key) return (s.$3, s.$4);
    }
  }
  return (Icons.notes_rounded, _blue);
}

/// Où va ce qui précède le premier titre d'un script écrit d'un bloc.
const _scriptDefault = {'video': 'corps', 'micro': 'question', 'maxime': 'maxime'};

/// D'autres noms pour un même temps.
const _scriptAlias = {
  'hook': 'accroche',
  'relance': 'relances',
  'camera': 'conclusion',
  'caméra': 'conclusion',
};

/// Le temps que nomme une ligne de titre (« ACCROCHE », « Question : »), ou rien.
String? _scriptHead(String line, String type) {
  final w = line.trim().toLowerCase().replaceFirst(RegExp(r'\s*:$'), '');
  final k = _scriptAlias[w] ?? w;
  return schemeOf(type).any((s) => s.$1 == k) ? k : null;
}

/// Découpe un script écrit d'un bloc, avec ses titres seuls sur leur ligne, en ses temps.
Map<String, String> splitScript(String text, String type) {
  final out = <String, List<String>>{};
  var at = _scriptDefault[type] ?? 'corps';
  for (final line in text.split('\n')) {
    final k = _scriptHead(line, type);
    if (k != null) {
      at = k;
      continue;
    }
    (out[at] ??= []).add(line);
  }
  return {
    for (final e in out.entries)
      if (e.value.join('\n').trim().isNotEmpty) e.key: e.value.join('\n').trim(),
  };
}

/// Les textes d'une tâche ou d'une de ses sous-tâches : ce qui se dit (le script, en ses
/// temps), ce qui s'affiche à l'écran (le hook), ce qui se colle sous la vidéo (la description).
class Texts {
  final String hook, description;
  final List<(String, String, String)> script; // (clé, libellé, texte)
  final List<(String, String)> extras; // ce qu'une conversation aurait ajouté d'autre
  const Texts(this.hook, this.description, this.script, this.extras);

  factory Texts.from(Map<String, dynamic> src, String type,
      {String note = '', bool others = false}) {
    String at(String k) => '${src[k] ?? ''}'.trim();
    final scheme = schemeOf(type);
    final keys = [for (final s in scheme) s.$1];
    var m = {for (final k in keys) k: at(k)};
    if (keys.contains('conclusion') && m['conclusion']!.isEmpty) m['conclusion'] = at('camera');
    final first = _scriptDefault[type] ?? 'corps';
    final raw = at('script');
    if (raw.isNotEmpty) {
      // Écrit d'un seul bloc, avec ses titres.
      m = {...m, ...splitScript(raw, type)};
    } else if (m.entries.every((e) => e.key == first || e.value.isEmpty) &&
        (m[first] ?? '').split('\n').any((l) => _scriptHead(l, type) != null)) {
      // Un ancien texte unique qui contient tout.
      m = splitScript(m[first]!, type);
    }
    const known = ['hook', 'description', 'script', 'camera'];
    return Texts(at('hook'), at('description'), [
      for (final s in scheme)
        if ((m[s.$1] ?? '').isNotEmpty) (s.$1, s.$2, m[s.$1]!),
    ], [
      if (others)
        for (final e in src.entries)
          if (!known.contains(e.key) && !keys.contains(e.key) && '${e.value}'.trim().isNotEmpty)
            (e.key, '${e.value}'.trim()),
      if (note.trim().isNotEmpty) ('Notes', note.trim()),
    ]);
  }

  /// Ceux d'une sous-tâche (une vidéo parmi trois), lus selon le type de sa tâche.
  factory Texts.ofSub(Sub s, String type) =>
      Texts.from(s.parts, type, note: s.note, others: true);

  /// Ceux que la tâche porte elle-même (le micro-trottoir du jour, la maxime du jour).
  factory Texts.ofTask(Task t) => Texts.from(t.meta, typeOf(t));

  /// Le script d'un trait, tel qu'il se dit : c'est ce que prend le bouton Copier.
  String get scriptText => script.map((x) => x.$3).join('\n\n');

  bool get any =>
      hook.isNotEmpty || description.isNotEmpty || script.isNotEmpty || extras.isNotEmpty;
}
