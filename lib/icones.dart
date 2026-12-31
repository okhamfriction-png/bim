// Les icônes de Bim : une seule table, la même au téléphone, au bureau et dans le widget. Dès
// qu'on voit une icône, on sait de quoi il s'agit : une story, une face cam, YouTube, un montage.
// Ce que Publier dessine aussi garde ici sa couleur et son motif.
//
// `python3 bin/icones.py` relit ce fichier et en tire ceux du bureau et d'Android : à relancer
// après chaque changement. Une ligne par icône et par règle, c'est ce qu'il sait lire.
import 'package:flutter/material.dart';

const _rouge = Color(0xFFF03A2E);
const _orange = Color(0xFFF97316);
const _ambre = Color(0xFFF59E0B);
const _citron = Color(0xFF84CC16);
const _vert = Color(0xFF22C55E);
const _turquoise = Color(0xFF14B8A6);
const _cyan = Color(0xFF0891B2);
const _ciel = Color(0xFF0EA5E9);
const _bleu = Color(0xFF3B82F6);
const _indigo = Color(0xFF6366F1);
const _violet = Color(0xFF8B5CF6);
const _rose = Color(0xFFEC4899);
const _gris = Color(0xFF64748B);

/// Ce que Material ne dessine pas (assets/BimIcones.ttf, fait par bin/icones.py).
class BimIcones {
  static const story = IconData(0xe900, fontFamily: 'BimIcones');
}

/// (nom, icône, couleur), par sujet.
const looks = <String, (String, IconData, Color)>{
  // Ce qui se tourne et se publie
  'youtube': ('YouTube', Icons.smart_display_rounded, _rouge),
  'short': ('Short', Icons.smartphone_rounded, _violet),
  'story': ('Story', BimIcones.story, _rose),
  'face': ('Face cam', Icons.video_camera_front_rounded, _bleu),
  'micro': ('Micro-trottoir', Icons.mic_rounded, _cyan),
  'maxime': ('Maxime', Icons.format_quote_rounded, _ambre),
  'actu': ('Actu', Icons.newspaper_rounded, _orange),
  'video': ('Vidéo', Icons.movie_creation_rounded, _violet),
  'vlog': ('Vlog', Icons.video_camera_back_rounded, _orange),
  'defi': ('Défi', Icons.track_changes_rounded, _vert),
  // Ce qu'on en fait
  'ecriture': ('Écriture', Icons.edit_rounded, _bleu),
  'tournage': ('Tournage', Icons.videocam_rounded, _orange),
  'montage': ('Montage', Icons.content_cut_rounded, _cyan),
  'publication': ('Publication', Icons.send_rounded, _indigo),
  'tri': ('Tri', Icons.rule_rounded, _ambre),
  'verif': ('À vérifier', Icons.fact_check_rounded, _vert),
  'ecoute': ('À écouter', Icons.headphones_rounded, _violet),
  // Destiny et la rue
  'theatre': ('Théâtre', Icons.theater_comedy_rounded, _violet),
  'repet': ('Répétition', Icons.groups_rounded, _rose),
  'promo': ('Promo', Icons.campaign_rounded, _orange),
  'drague': ('Drague de rue', Icons.favorite_rounded, _rose),
  'rue': ('Dans la rue', Icons.directions_walk_rounded, _cyan),
  // La mission
  'mission': ('Mission', Icons.work_rounded, _bleu),
  'code': ('Technique', Icons.terminal_rounded, _indigo),
  'message': ('Message', Icons.forward_to_inbox_rounded, _bleu),
  'appel': ('Appel', Icons.call_rounded, _rouge),
  // Le reste
  'rappel': ('Rappel', Icons.notifications_active_rounded, _vert),
  'bilan': ('Bilan', Icons.bar_chart_rounded, _vert),
  'admin': ('Papiers', Icons.description_rounded, _gris),
  'installation': ('Installation', Icons.install_mobile_rounded, _cyan),
  'achat': ('Achat', Icons.shopping_cart_rounded, _orange),
  'cle': ('Accès', Icons.key_rounded, _gris),
  'menage': ('Ménage', Icons.cleaning_services_rounded, _citron),
  'linge': ('Linge', Icons.local_laundry_service_rounded, _citron),
  'medical': ('Médical', Icons.medical_services_rounded, _rouge),
  'famille': ('Enfants', Icons.family_restroom_rounded, _turquoise),
  'sport': ('Sport', Icons.fitness_center_rounded, _vert),
  'trajet': ('Trajet', Icons.train_rounded, _ciel),
  'repas': ('Repas', Icons.restaurant_rounded, _orange),
  'sommeil': ('Coucher', Icons.bedtime_rounded, _indigo),
  'evenement': ('Événement', Icons.event_rounded, _gris),
  // Les cinq cases Santé
  'physique': ('Santé physique', Icons.favorite_rounded, _vert),
  'mentale': ('Santé mentale', Icons.psychology_rounded, _violet),
  'reveil': ('Réveil', Icons.alarm_rounded, _ambre),
  'lecture': ('Lecture', Icons.menu_book_rounded, _ciel),
  'telephone': ('Téléphone', Icons.no_cell_rounded, _turquoise),
};

/// Ce qu'un titre dit de lui-même, sans accents ni majuscules. D'abord le geste, quand il ouvre
/// le titre (« Monter un Reel » est un montage), puis le sujet. La première règle qui prend gagne.
const lookRules = <(String, String)>[
  ('appel', r'^(appel|appeler|rappeler|call|telephoner)\b'),
  ('installation', r'^(installer|reinstaller|telecharger)\b|^mettre a jour\b.*\b(app|applis?|application|apk|version|telephone|tablette|bim|publier|destinystory)\b'),
  ('ecoute', r'^(ecouter|reecouter)\b'),
  ('verif', r'^(valider|verifier|relire|controler|tester|regarder|revoir|choisir)\b'),
  ('tri', r'^(trier|tri|selectionner)\b'),
  ('montage', r'^(monter|remonter|montage|couper|sous-titrer)\b'),
  ('achat', r'^(acheter|commander)\b'),
  ('message', r'^(relance|relancer|repondre|envoyer|contacter|postuler|ecrire a)\b'),
  ('publication', r'^(publier|poster|programmer|mettre en ligne)\b'),
  ('ecriture', r'^(ecrire|rediger|dicter|noter)\b'),
  ('installation', r'\bapk\b'),
  ('story', r'\b(story|stories)\b'),
  ('face', r'\bface[ -]?cam(era)?\b'),
  ('micro', r'\bmicros?[ -]trottoirs?\b'),
  ('maxime', r'\bmaximes?\b'),
  ('actu', r'\b(actus?|actualites?)\b'),
  ('short', r'\b(shorts?|reels?|tiktok)\b'),
  ('youtube', r'\byoutube\b'),
  ('tournage', r'^(tourner|tournage|filmer)\b'),
  ('promo', r'\b(promo|affiches?|billets?|billetterie)\b'),
  ('repet', r'\brepet'),
  ('theatre', r'\b(impro|theatre|spectacles?|sketchs?|representation|destiny)\b'),
  ('code', r'\b(java|spring|kafka|docker|code|revisions?|technique)\b'),
  ('bilan', r'\b(bilan|ventes|chiffres|stats?|statistiques|kpi|compta)\b'),
  ('defi', r'\bdefis?\b'),
  ('vlog', r'\bvlogs?\b'),
  ('mission', r'\b(entretien|reunion|meeting|cv|recruteurs?|mission|esn|candidatures?)\b'),
  ('linge', r'\b(linge|lessive)\b'),
  ('menage', r'\b(menage|vaisselle|poubelles?)\b'),
  ('achat', r'\bcourses\b'),
  ('cle', r'\b(coffre|mots? de passe|jeton)\b'),
  ('medical', r'\b(medecin|docteur|dentiste|kine|osteo|ophtalmo|hopital|prise de sang|vaccin)\b'),
  ('admin', r'\b(dossier|papiers?|contrat|impots?|factures?|avocat)\b'),
  ('reveil', r'\b(reveil|lever|debout)\b'),
  ('sport', r'\b(sport|muscu|musculation|footing)\b|^(salle|course|marche)\b'),
  ('trajet', r'\b(paris|train|trajet|rer|route)\b'),
  ('repas', r'\b(repas|manger|midi|diner|dejeuner)\b'),
  ('sommeil', r'\b(coucher|dodo|nuit|sommeil)\b'),
  ('famille', r'\b(nael|enfants?|fils|filles?|famille|ecole)\b'),
  ('lecture', r'\b(lecture|lire|livres?)\b'),
  ('rue', r'\b(rue|dehors)\b'),
];
final _rules = [for (final (k, r) in lookRules) (k, RegExp(r))];

const _plain = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i',
  'ô': 'o', 'ö': 'o', 'û': 'u', 'ü': 'u', 'ù': 'u', 'ç': 'c', 'œ': 'oe', '’': '\'',
};

/// Un texte en minuscules, sans ses accents : ce qui se compare.
String sansAccents(String s) => s.toLowerCase().split('').map((c) => _plain[c] ?? c).join();

/// Le sujet que dit un titre, ou rien. Retenu : les points le demandent pour chaque tâche.
String? guessLook(String title) => _said.putIfAbsent(title, () => _guess(title));
final _said = <String, String?>{};

String? _guess(String title) {
  final s = sansAccents(title.trim());
  for (final (k, r) in _rules) {
    if (r.hasMatch(s)) return k;
  }
  return null;
}

IconData lookIcon(String k) => (looks[k] ?? looks['admin']!).$2;
Color lookColor(String k) => (looks[k] ?? looks['admin']!).$3;
