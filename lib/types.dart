// Les six types de tâche de l'écran Tout : une icône, une couleur, et ce qu'on voit quand on
// déplie la tâche. Les types de points (`kinds`, dans models.dart) servent au score du sprint
// et vivent à part : ici on ne décrit que ce qui se lit d'un coup d'œil.
import 'package:flutter/material.dart';

import 'models.dart';

/// (libellé, icône, couleur). Six couleurs bien distinctes, les mêmes partout dans l'appli.
const taskTypes = <String, (String, IconData, Color)>{
  'video': ('Vidéo', Icons.movie_creation_rounded, Color(0xFF8B5CF6)),
  'micro': ('Micro-trottoir', Icons.record_voice_over_rounded, Color(0xFF0EA5E9)),
  'maxime': ('Maxime de rue', Icons.signpost_rounded, Color(0xFFF59E0B)),
  'admin': ('Administratif', Icons.description_rounded, Color(0xFF64748B)),
  'appel': ('Appel', Icons.call_rounded, Color(0xFFEF4444)),
  'rappel': ('Rappel', Icons.notifications_active_rounded, Color(0xFF10B981)),
};

const typeOrder = ['appel', 'video', 'micro', 'maxime', 'admin', 'rappel'];

/// Nom court, pour les six pastilles côte à côte sous le champ d'ajout.
const typeShorts = <String, String>{
  'video': 'Vidéo',
  'micro': 'Micro',
  'maxime': 'Maxime',
  'admin': 'Admin',
  'appel': 'Appel',
  'rappel': 'Rappel',
};
String typeShort(String k) => typeShorts[k] ?? 'Admin';

String typeName(String k) => taskTypes[k]?.$1 ?? 'Administratif';
IconData typeIcon(String k) => taskTypes[k]?.$2 ?? Icons.description_rounded;
Color typeColor(String k) => taskTypes[k]?.$3 ?? const Color(0xFF64748B);

/// Le type d'une tâche : celui qu'elle porte, sinon celui qu'on devine de son type de points,
/// de son appel ou de sa catégorie. Aucune ancienne tâche ne se retrouve sans couleur.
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
  if (t.cat == 'Contenu' || t.cat == 'Destiny') return 'video';
  return 'admin';
}

/// Ce qu'on écrit sur une tâche, par type : (clé dans `meta`, libellé, plusieurs lignes).
/// Le descriptif libre (`note`) reste là pour tous les types ; pour une vidéo, c'est le script.
const typeFields = <String, List<(String, String, bool)>>{
  'video': [('script', 'Script', true)],
  'micro': [
    ('question', 'Question posée', false),
    ('relances', 'Relances', true),
    ('objectif', 'Objectif (ex. 20 personnes)', false),
  ],
  'maxime': [
    ('question', 'Question posée', false),
    ('maxime', 'Maxime', true),
    ('camera', 'Phrase caméra', true),
  ],
  'admin': [],
  'appel': [
    ('qui', 'Qui', false),
    ('pourquoi', 'Pourquoi', true),
  ],
  'rappel': [],
};

/// Le texte du champ, vide si la tâche ne l'a pas.
String fieldOf(Task t, String key) => '${t.meta[key] ?? ''}'.trim();

/// Les champs remplis d'une tâche, prêts à afficher dans le déroulé.
List<(String, String, bool)> filledFields(Task t) =>
    [for (final f in typeFields[typeOf(t)] ?? const <(String, String, bool)>[])
      if (fieldOf(t, f.$1).isNotEmpty) f];
