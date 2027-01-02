import 'models.dart';

// Une idée est une sous-tâche éditoriale. Elle ne modifie ni le score,
// ni le nombre de prises, ni les cases quotidiennes de la tâche parente.
extension IdeesTache on Task {
  List<Map<String, dynamic>> get idees => [
    for (final item in (meta['idees'] as List? ?? const []).whereType<Map>())
      Map<String, dynamic>.from(item),
  ];
  bool ajouterIdee(String valeur, {String? genre}) {
    final texte = valeur.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (texte.isEmpty ||
        idees.any((i) => i['texte'] == texte || i['texte'] == valeur)) {
      return false;
    }
    meta['idees'] = [
      ...idees,
      {'texte': texte, 'etat': 'reserve', 'genre': ?genre},
    ];
    return true;
  }

  /// L'idée de la liste qui dit déjà ça, aux majuscules près.
  Map<String, dynamic>? ideeDite(String valeur) {
    final dite = ideePropre(valeur).toLowerCase();
    return idees
        .where((i) => '${i['texte']}'.toLowerCase() == dite)
        .firstOrNull;
  }

  List<Map<String, dynamic>> get suggestions {
    final active = idees.where((i) => i['etat'] != 'faite').toList();
    final indices = active.asMap().map((k, v) => MapEntry(v, k));
    active.sort((a, b) {
      final cmp = scoreIdee(a).compareTo(scoreIdee(b));
      return cmp == 0 ? indices[a]!.compareTo(indices[b]!) : cmp;
    });
    return active;
  }

  /// Tournée ce `jour`-là. Sans jour, seulement mise de côté : elle ne compte pas comme faite, et décocher la
  /// tâche ne la fait pas revenir.
  bool archiverIdee(String texte, [String? jour]) {
    final list = idees;
    final item = list
        .where((i) => i['texte'] == texte && i['etat'] != 'faite')
        .firstOrNull;
    if (item == null) return false;
    item['avantArchive'] = item['etat'];
    item['etat'] = 'faite';
    item[jour == null ? 'rangeeLe' : 'realiseeLe'] =
        jour ?? ymd(DateTime.now());
    meta['idees'] = list;
    return true;
  }

  void restaurerIdee(String texte) {
    final list = idees;
    final item = list
        .where((i) => i['texte'] == texte && i['etat'] == 'faite')
        .firstOrNull;
    if (item == null) return;
    item['etat'] = item.remove('avantArchive') ?? 'reserve';
    item
      ..remove('realiseeLe')
      ..remove('rangeeLe')
      ..remove('corbeilleLe');
    meta['idees'] = list;
  }

  /// Ce qui se relit dans les archives : pas une idée devenue vidéo, elle vit dans sa tâche.
  List<Map<String, dynamic>> get archivees =>
      idees.where((i) => i['etat'] == 'faite' && i['video'] == null).toList();

  void jeterIdee(String texte) {
    final item = idees
        .where((x) => x['texte'] == texte && x['video'] == null)
        .firstOrNull;
    if (item == null) return;
    if (item['etat'] != 'faite') item['avantArchive'] = item['etat'];
    item['etat'] = 'faite';
    item['corbeilleLe'] = ymd(DateTime.now());
    remettreIdee(item);
  }

  /// Remet une idée telle qu'elle était : c'est « Annuler ».
  void remettreIdee(Map<String, dynamic> avant) => meta['idees'] = [
    for (final i in idees) i['texte'] == avant['texte'] ? avant : i,
  ];

  void avancerIdee(String jour, bool avant, bool fait) {
    if (!avant || fait || jour != ymd(DateTime.now())) return;
    for (final i in idees.where((i) => i['realiseeLe'] == jour)) {
      restaurerIdee(i['texte']);
    }
  }

  bool get faceCam => meta['formatIdees'] == 'face' && counts;

  /// Ce qu'elle compte, ce sont des gens (approches, conversations…) : ses idées ne disent pas combien.
  bool get compteDesGens => RegExp(
    'approche|conversation|participant|personne|échange|abordage|rencontre|contact|prospect|gens',
    caseSensitive: false,
  ).hasMatch(countUnit);

  /// Cocher ses idées suffit à la compter : dix stories faites, dix fois ses points.
  bool get ideesComptent => subs.isEmpty && !compteDesGens;

  /// Toutes celles qu'on vient de faire, ou aucune si l'une d'elles n'est plus à faire.
  bool archiverIdees(Set<String> titres, String jour) {
    final actifs = suggestions.map((i) => i['texte']).toSet();
    if (titres.isEmpty || !actifs.containsAll(titres)) return false;
    for (final titre in titres) {
      archiverIdee(titre, jour);
    }
    return true;
  }

  String get consignes {
    final legacy = idees.map((i) => '💡 ${i['texte']}').toSet();
    return (faceCam
            ? note.replaceAll(
                'Saisis le nombre de prises tournées. Une seule idée avance, même avec plusieurs prises.',
                'Coche les vidéos réalisées. Une vidéo = un point.',
              )
            : note)
        .split('\n')
        // « Maison · Étendre le linge » sous « Étendre le linge » : le titre le dit déjà.
        .where(
          (l) => !legacy.contains(l) && l.split(' · ').last.trim() != title,
        )
        .join('\n')
        .trim();
  }

  String get formatIdee =>
      const {
        'story': 'Story',
        'micro': 'Micro-trottoir',
        'jeu': 'Impro et défis',
        'face': 'Face caméra',
        'youtube': 'YouTube',
        'montage': 'Montage',
      }[meta['formatIdees']] ??
      '';
}

/// Ce qu'il y a à faire d'une vidéo, selon son étape dans Publier.
const _gestes = {
  'Écriture': 'écrire',
  'Tournage': 'filmer',
  'Plans Higgsfield': 'plans Higgsfield',
  'Montage': 'monter',
};

/// Le titre d'une tâche ce jour-là. « YouTube · monter » le samedi, sauf si une vidéo YouTube est en
/// cours dans Publier : c'est alors son étape à elle, on ne monte pas ce qui n'est pas écrit.
String titreDuJour(Task t, DateTime jour, Iterable<Task> toutes) {
  final titres = t.meta['titresJour'];
  if (titres is! Map) return t.title;
  if (t.meta['formatIdees'] == 'youtube') {
    final encours =
        [
          for (final v in toutes)
            if (v.open && v.video['format'] == 'youtube' && v.nextSub != null)
              v,
        ]..sort(
          (a, b) => a.prio != b.prio
              ? a.prio.compareTo(b.prio)
              : a.rank.compareTo(b.rank),
        );
    final geste = _gestes[encours.firstOrNull?.nextSub?.title];
    if (geste != null) return 'YouTube · $geste';
  }
  return titres['${jour.weekday}'] ?? t.title;
}

/// Une idée comme on la garde : sur une ligne, une majuscule au début.
String ideePropre(String valeur) {
  final t = valeur.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

String sujet(Map<String, dynamic> item) {
  final text = (item['texte'] as String)
      .split(RegExp(r'(?<=[.!?])\s| — |\n'))
      .first;
  return item['resume'] ??
      (text.runes.length > 58
          ? '${String.fromCharCodes(text.runes.take(55)).replaceFirst(RegExp(r'\s+\S*$'), '')}…'
          : text);
}

/// La ligne sous le sujet : le début de ce que l'idée dit de plus ; vide si elle tient dans son sujet.
String ligneIdee(Map<String, dynamic> item) {
  final texte = (item['texte'] as String).trim(), titre = sujet(item);
  final debut = titre.endsWith('…')
      ? titre.substring(0, titre.length - 1)
      : titre;
  final reste = texte.startsWith(debut)
      ? texte.substring(debut.length).replaceFirst(RegExp(r'^[\s—.:-]+'), '')
      : texte;
  return reste.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool enCorbeille(Map i) => i['realiseeLe'] != null || i['corbeilleLe'] != null;

int prioriteIdee(Map i) {
  final p = i['priorite'];
  return p is int && p >= 0 && p <= 4
      ? p
      : i['etat'] == 'prevue'
      ? 0
      : 2;
}

int scoreIdee(Map<String, dynamic> i) {
  final priority = prioriteIdee(i);
  final effort =
      i['effort'] ??
      (RegExp(
            '100 |plusieurs sorties|montage|vérifier',
            caseSensitive: false,
          ).hasMatch(i['texte'])
          ? 3
          : RegExp(
              'personnages|complice|switch|rejoue',
              caseSensitive: false,
            ).hasMatch(i['texte'])
          ? 2
          : 1);
  return priority * 10000 +
      ((i['ordreIdee'] as int?) ?? 100 + (effort as int)).clamp(0, 9999);
}
