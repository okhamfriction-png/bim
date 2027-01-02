import 'dart:convert';
import 'dart:math';

import 'themes.dart';

int nowMs() => DateTime.now().millisecondsSinceEpoch;

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOf(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

// ---- Rappels qui reviennent ----
// `repeat` : 'semaine' ou 'mois' ('an' reste lu pour les anciens). Chaque semaine : `days`,
// les jours choisis (1 = lundi … 7 = dimanche), un ou plusieurs ; sans eux, le jour de sa
// date. Chaque mois : `dom`, le jour du mois ; sans lui, celui de sa date.

/// Le jour `dom` de ce mois-là, ramené au dernier jour quand le mois est plus court.
DateTime domIn(int y, int m, int dom) {
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, dom > last ? last : dom);
}

List<int> reminderDays(Map<String, dynamic> e) =>
    [for (final d in (e['days'] as List?) ?? const []) (d as num).toInt()];
int reminderDom(Map<String, dynamic> e) => (e['dom'] as num?)?.toInt() ?? 0;

/// Ce rappel tombe-t-il ce jour-là ? Sa date, ou un de ses passages suivants s'il revient.
bool reminderOccursOn(Map<String, dynamic> e, DateTime day) {
  final d = ymd(day);
  final date = '${e['date'] ?? ''}';
  if (date == d) return true;
  final repeat = '${e['repeat'] ?? ''}';
  if (repeat.isEmpty || e['done'] == true || date.length != 10 || d.compareTo(date) < 0) {
    return false;
  }
  final first = dateOf(date);
  switch (repeat) {
    case 'semaine':
      final days = reminderDays(e);
      return (days.isEmpty ? [first.weekday] : days).contains(day.weekday);
    case 'mois':
      final dom = reminderDom(e);
      return day.day == domIn(day.year, day.month, dom > 0 ? dom : first.day).day;
    case 'an':
      return day.month == first.month && day.day == first.day;
  }
  return false;
}

/// « Chaque lundi et jeudi », « Le 15 de chaque mois » : le rythme d'un rappel, en clair.
String reminderRepeatSay(Map<String, dynamic> e) {
  const names = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
  final date = '${e['date'] ?? ''}';
  switch ('${e['repeat'] ?? ''}') {
    case 'semaine':
      var days = reminderDays(e);
      if (days.isEmpty && date.length == 10) days = [dateOf(date).weekday];
      if (days.length == 7) return 'Tous les jours';
      if (days.isEmpty) return 'Chaque semaine';
      final l = [for (final d in days) names[d - 1]];
      return 'Chaque ${l.length > 1 ? '${l.sublist(0, l.length - 1).join(', ')} et ${l.last}' : l.first}';
    case 'mois':
      var dom = reminderDom(e);
      if (dom == 0) dom = date.length == 10 ? dateOf(date).day : 1;
      return 'Le ${dom == 1 ? '1er' : dom} de chaque mois';
    case 'an':
      return 'Chaque année';
  }
  return '';
}

final _rnd = Random();
String newId() {
  const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(8, (_) => c[_rnd.nextInt(c.length)]).join();
}

/// Catégories, dans l'ordre de priorité. Le Parking n'apparaît jamais dans Maintenant.
const cats = ['Mission', 'Contenu', 'Destiny', 'Personnel', 'Parking'];

/// Types de tâche qui rapportent des points de valeur : (nom, unité au pluriel, points par
/// unité par défaut). Une tâche n'a qu'un type : pas de cumul.
const kinds = <String, (String, String, int)>{
  'rue': ('Rue', 'blocs', 3),
  'paris': ('Vidéo Paris', 'vidéos', 2),
  'montee': ('Vidéo montée', 'vidéos', 2),
  'short': ('Short', 'shorts', 1),
  'rangement': ('Rangement', 'jours', 1),
  'recap': ('Récap', 'récaps', 3),
  'echauffement': ('Échauffement', 'sprints', 2),
};

/// Le barème : (nom, ce qui compte pour une unité, points par unité par défaut), par type de
/// tâche. Une unité, c'est ce qu'il compte en cochant (une personne interrogée, une maxime,
/// une vidéo), sinon une sous-tâche cochée, sinon la tâche elle-même. `autre` : toute tâche
/// à laquelle il n'a pas donné de type. Pas de cible : on compte, c'est tout.
const pointTypes = <String, (String, String, int)>{
  'video': ('Vidéo', 'Par vidéo', 1),
  'micro': ('Micro-trottoir', 'Par personne interrogée', 1),
  'maxime': ('Maxime de rue', 'Par maxime', 2),
  'theatre': ('Théâtre', 'Par tâche ou sous-tâche', 1),
  'drague': ('Drague de rue', 'Par approche', 1),
  'menage': ('Tâche ménagère', 'Par tâche ou sous-tâche', 1),
  'admin': ('Administratif', 'Par tâche ou sous-tâche', 2),
  'appel': ('Appel', 'Par appel', 1),
  'rappel': ('Rappel', 'Par rappel', 1),
  'autre': ('Autres tâches', 'Par tâche ou sous-tâche', 1),
};

/// Types payés une seule fois, quand la tâche entière est validée : ses sous-tâches
/// (les prises à publier) ne rapportent rien une par une.
const wholeKinds = {'echauffement'};

/// Demandes de rue dans un bloc.
const askPerBlock = 20;

/// Ce qu'on note à la fin d'un bloc de rue : (clé, libellé, vrai si c'est un nombre).
const blockFields = <(String, String, bool)>[
  ('approches', 'Approches (sur 20)', true),
  ('avant', 'Abonnés de la page avant', true),
  ('apres', 'Abonnés de la page après', true),
  ('demandes', 'Demandes de place faites', true),
  ('oui', 'Nombre de oui', true),
  ('objection', 'Objection la plus entendue', false),
  ('changer', 'Une chose à changer au bloc suivant', false),
];

/// Un jeton bonus à dépenser tous les 30 points gagnés en abordage de rue.
const bonusEvery = 30;

/// Une sous-tâche : un titre et une case à cocher. Ses textes (`parts`) se lisent par
/// `Texts.ofSub`, dans types.dart : le découpage d'un script dépend du type de la tâche.
/// Le singulier d'une unité écrite au pluriel (« approches » → « approche »). Les mots qui
/// finissent par un « s » au singulier le gardent.
String singular(String unit) {
  const same = {'fois', 'repas', 'cours', 'pas', 'mois', 'corps', 'temps', 'bras', 'colis', 'avis'};
  return unit
      .split(' ')
      .map((w) => w == 'stories'
          ? 'story'
          : w.length > 2 && w.endsWith('s') && !same.contains(w.toLowerCase())
              ? w.substring(0, w.length - 1)
              : w)
      .join(' ');
}

class Sub {
  String title;
  bool done;
  int? doneAt; // instant où la case a été cochée
  String result; // résultat propre à la sous-tâche (score d'une prise d'échauffement)
  String note; // le texte long de la sous-tâche : un script, un plan, des consignes
  Map<String, String> parts; // hook, description, et les temps du script (selon le type)
  Map<String, dynamic> data; // résultat chiffré d'un bloc de rue (clés de `blockFields`)
  Sub(this.title,
      {this.done = false,
      this.doneAt,
      this.result = '',
      this.note = '',
      Map<String, String>? parts,
      Map<String, dynamic>? data})
      : data = data ?? {},
        parts = parts ?? {};

  int? count(String k) => (data[k] as num?)?.toInt();

  // ---- Prise d'échauffement : secondes tenues avant le premier « euh », levier joué ou non ----
  int? get held => count('duree');
  bool get noted => (held ?? 0) > 0;
  bool get leverOk => data['levierOk'] == true;

  /// Prise réussie : le levier du jour a été joué avant le premier « euh ».
  bool get success => noted && leverOk;

  /// Abonnés gagnés pendant le bloc, si les deux compteurs sont notés.
  int? get gained => count('avant') != null && count('apres') != null ? count('apres')! - count('avant')! : null;

  /// « 20/20 · +3 abonnés · 1/4 places », vide si rien n'est noté.
  String get blockSummary => [
        if (count('approches') != null) '${count('approches')}/$askPerBlock',
        if (gained != null) '${gained! >= 0 ? '+' : ''}$gained ab.',
        if (count('demandes') != null || count('oui') != null)
          '${count('oui') ?? 0}/${count('demandes') ?? 0} places',
      ].join(' · ');
  factory Sub.fromJson(Map<String, dynamic> j) => Sub((j['title'] ?? '') as String,
      done: (j['done'] ?? false) as bool,
      doneAt: (j['doneAt'] as num?)?.toInt(),
      result: '${j['result'] ?? ''}',
      note: '${j['note'] ?? ''}',
      parts: j['parts'] is Map
          ? {for (final e in (j['parts'] as Map).entries) '${e.key}': '${e.value ?? ''}'}
          : null,
      data: j['data'] is Map ? Map<String, dynamic>.from(j['data'] as Map) : null);
  Map<String, dynamic> toJson() => {
        'title': title,
        'done': done,
        if (doneAt != null) 'doneAt': doneAt,
        if (result.isNotEmpty) 'result': result,
        if (note.isNotEmpty) 'note': note,
        if (parts.isNotEmpty) 'parts': parts,
        if (data.isNotEmpty) 'data': data,
      };
}

/// Une tâche. Format partagé avec la commande `bin/bim`.
/// Les mois en court, pour les échéances lues sur une ligne.
const shortMonths = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.',
];

class Task {
  String id;
  String title;
  String note;
  String domain; // catégorie
  int priority; // P0 (le plus urgent) à P3 ; d'anciennes tâches portent encore 4 (voir `prio`)
  String source; // conversation ou agent qui a créé la tâche
  List<String> links; // liens, vidéos, images
  double rank;
  String status; // todo | done | dropped (abandonnée à une clôture : gardée, plus affichée)
  int createdAt;
  int updatedAt;
  int? doneAt;
  String? pickedOn; // jour (aaaa-mm-jj) où elle a été choisie parmi les 3 tâches du jour
  bool call; // appel ou entretien de mission : passe devant tout
  String? sprint; // lundi (aaaa-mm-jj) du sprint d'une semaine où elle est rangée
  bool deleted;
  List<Sub> subs; // sous-tâches (aucune pour une tâche simple)
  bool archived; // tâche terminée rangée dans les archives
  String result; // résultat facultatif, montré dans la revue (« 2 venus »)
  String kind; // type de points de valeur (clé de `kinds`), vide = aucun
  Map<String, dynamic> meta; // réservé aux échauffements : niveau, durée, cible, leviers

  Task({
    String? id,
    required this.title,
    this.note = '',
    this.domain = 'Mission',
    this.priority = 2,
    this.source = '',
    List<String>? links,
    this.rank = 0,
    this.status = 'todo',
    int? createdAt,
    int? updatedAt,
    this.doneAt,
    this.pickedOn,
    this.call = false,
    this.sprint,
    this.deleted = false,
    List<Sub>? subs,
    this.result = '',
    this.kind = '',
    this.archived = false,
    Map<String, dynamic>? meta,
  })  : id = id ?? newId(),
        meta = meta ?? {},
        subs = subs ?? [],
        links = links ?? [],
        createdAt = createdAt ?? nowMs(),
        updatedAt = updatedAt ?? nowMs();

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        note: (j['note'] ?? '') as String,
        domain: (j['domain'] ?? 'Personnel') as String,
        priority: ((j['priority'] ?? 2) as num).toInt().clamp(0, 4),
        source: (j['source'] ?? '') as String,
        links: ((j['links'] ?? []) as List).map((e) => '$e').toList(),
        rank: ((j['rank'] ?? 0) as num).toDouble(),
        status: (j['status'] ?? 'todo') as String,
        createdAt: ((j['createdAt'] ?? 0) as num).toInt(),
        updatedAt: ((j['updatedAt'] ?? 0) as num).toInt(),
        doneAt: (j['doneAt'] as num?)?.toInt(),
        pickedOn: j['pickedOn'] as String?,
        call: (j['call'] ?? false) as bool,
        sprint: j['sprint'] as String?,
        deleted: (j['deleted'] ?? false) as bool,
        subs: ((j['subs'] ?? []) as List)
            .map((e) => Sub.fromJson(e as Map<String, dynamic>))
            .toList(),
        result: (j['result'] ?? '') as String,
        kind: (j['kind'] ?? '') as String,
        archived: (j['archived'] ?? false) as bool,
        meta: j['meta'] is Map ? Map<String, dynamic>.from(j['meta'] as Map) : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'note': note,
        'domain': domain,
        'priority': priority,
        'source': source,
        'links': links,
        'rank': rank,
        'status': status,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'doneAt': doneAt,
        'pickedOn': pickedOn,
        'call': call,
        'sprint': sprint,
        'deleted': deleted,
        if (subs.isNotEmpty) 'subs': [for (final s in subs) s.toJson()],
        if (result.isNotEmpty) 'result': result,
        if (kind.isNotEmpty) 'kind': kind,
        if (archived) 'archived': true,
        if (meta.isNotEmpty) 'meta': meta,
      };

  /// Catégorie reconnue (les anciennes valeurs retombent sur Mission ou Personnel).
  String get cat =>
      cats.contains(domain) ? domain : (domain == 'Travail' ? 'Mission' : 'Personnel');
  int get catRank => cats.indexOf(cat);
  bool get parked => cat == 'Parking';
  bool get open => !deleted && status == 'todo';

  // ---- Vidéos de Publier (`bim video`) ----
  /// Ce que Publier a dit de cette vidéo : son format, son étape. Vide pour toute autre tâche.
  Map get video => meta['video'] is Map ? meta['video'] as Map : const {};

  /// Une vidéo de Publier : ses étapes sont ses sous-tâches, et c'est lui qui les coche.
  bool get fromPublier => video.isNotEmpty;
  String get sousTexte => '${video['sousTexte'] ?? ''}';

  /// Une fois deux copies réunies, ce que Publier a écrit en dernier reste, même si l'autre copie
  /// a été touchée après (sa priorité, son jour).
  void keepVideo(Task other) {
    if (((other.video['maj'] ?? 0) as num) <= ((video['maj'] ?? 0) as num)) return;
    title = other.title;
    note = other.note;
    subs = other.subs;
    status = other.status;
    doneAt = other.doneAt;
    archived = other.archived;
    meta['video'] = other.video;
  }

  /// Terminée pour de bon : cochée, et toutes ses sous-tâches aussi.
  bool get complete => status == 'done' && subs.every((s) => s.done);

  /// Reports d'un sprint au suivant, décidés à la clôture.
  int get reports => (meta['reports'] as num?)?.toInt() ?? 0;
  String? get reportedFrom => meta['reporteDe'] as String?;
  int get subsDone => subs.where((s) => s.done).length;
  String get progress => '$subsDone/${subs.length}';

  /// Type de points : celui choisi, sinon celui annoncé au début du titre (« Rue · … »).
  String get kindOf {
    if (kinds.containsKey(kind)) return kind;
    final s = title.toLowerCase();
    if (s.startsWith('rue ·')) return 'rue';
    if (s.startsWith('vidéo paris')) return 'paris';
    if (s.startsWith('vidéo montée')) return 'montee';
    if (s.startsWith('short ·')) return 'short';
    if (s.startsWith('rangement ·')) return 'rangement';
    if (s.startsWith('récap ·')) return 'recap';
    if (s.startsWith('échauffement ·')) return 'echauffement';
    return '';
  }

  /// Unités à livrer : une par sous-tâche, sinon la tâche elle-même.
  bool get whole => wholeKinds.contains(kindOf);

  /// Sa priorité, telle qu'elle se lit partout : de P0 à P3. Une ancienne P4 est une P3.
  int get prio => min(priority, 3);

  /// La ligne du barème qui la paie : le type qu'il lui a donné, un appel, sinon « autre ».
  String get pointsType {
    final k = '${meta['type'] ?? ''}';
    if (k != 'autre' && pointTypes.containsKey(k)) return k;
    return call ? 'appel' : 'autre';
  }

  /// Points par unité réglés sur cette tâche-là ; null : ceux de son type.
  int? get ownPoints => (meta['points'] as num?)?.toInt();

  /// Record du sprint : le plus de secondes tenues avant le premier « euh » (null si rien n'est noté).
  int? get best {
    final r = [for (final s in subs) if (s.noted) s.held!];
    return r.isEmpty ? null : r.reduce(max);
  }
  int get successes => subs.where((s) => s.success).length;
  int get unitsTotal => subs.isEmpty || whole ? 1 : subs.length;
  int get unitsDone => subs.isEmpty || whole ? (status == 'done' ? 1 : 0) : subsDone;
  Sub? get nextSub => subs.where((s) => !s.done).firstOrNull;
  bool get pickedToday => pickedOn == ymd(DateTime.now());

  /// Le jour à venir où il l'a posée (aaaa-mm-jj) ; vide si aucun.
  String get jourPose =>
      !repeats && (pickedOn ?? '').compareTo(ymd(DateTime.now())) > 0 ? pickedOn! : '';
  bool doneOn(DateTime d) =>
      doneAt != null && ymd(DateTime.fromMillisecondsSinceEpoch(doneAt!)) == ymd(d);

  // ---- Tâches qui reviennent ----
  // Une tâche peut revenir : certains jours de la semaine (une ou plusieurs fois), chaque
  // mois, chaque année, ou à des dates choisies. Elle n'est alors jamais « terminée » : elle
  // est faite, ou pas, pour un jour donné. Les jours faits sont gardés dans `meta.faits`.

  /// 'jours' | 'mois' | 'an' | 'dates', vide si la tâche ne revient pas.
  String get repeat => '${meta['repete'] ?? ''}';
  bool get repeats => const {'jours', 'mois', 'an', 'dates'}.contains(repeat);

  /// Jours de la semaine où elle revient : 1 = lundi … 7 = dimanche.
  List<int> get repeatDays =>
      [for (final d in (meta['jours'] as List?) ?? const []) (d as num).toInt()];

  /// Les jours retenus les semaines avec les enfants ; vide = les mêmes que d'habitude.
  List<int> get repeatKidDays =>
      neverKids ? const [] : [for (final d in (meta['joursAvec'] as List?) ?? const []) (d as num).toInt()];

  /// Jamais les semaines avec les enfants : tous leurs jours ont été retirés.
  bool get neverKids => meta['jamaisAvec'] == true;
  bool get splitsOnKids => neverKids || repeatKidDays.isNotEmpty;

  /// Les jours des semaines avec les enfants ; aucun = jamais.
  set repeatKidDays(List<int> l) {
    meta.remove('jamaisAvec');
    meta.remove('joursAvec');
    if (l.isEmpty) {
      meta['jamaisAvec'] = true;
    } else {
      meta['joursAvec'] = l.toList()..sort();
    }
  }

  /// Dates choisies (aaaa-mm-jj) pour le mode 'dates'.
  List<String> get repeatDates =>
      [for (final d in (meta['dates'] as List?) ?? const []) '$d'];

  /// Le jour de référence des retours mensuels et annuels : celui de la création.
  DateTime get repeatFrom {
    final s = '${meta['depuis'] ?? ''}';
    return s.length == 10
        ? dateOf(s)
        : DateTime.fromMillisecondsSinceEpoch(createdAt);
  }

  /// Les jours où elle a été faite (aaaa-mm-jj), pour les chiffres de la semaine.
  List<String> get doneDays =>
      [for (final d in (meta['faits'] as List?) ?? const []) '$d'];

  /// Les jours où il a dit « pas aujourd'hui » (aaaa-mm-jj) : elle n'y est ni attendue, ni ratée.
  List<String> get skipped => [for (final d in (meta['sauf'] as List?) ?? const []) '$d'];
  bool skippedOn(DateTime d) => skipped.contains(ymd(d));

  /// Les jours où il l'a mise en plus (aaaa-mm-jj), hors de ses jours habituels.
  List<String> get ajoutee => [for (final d in (meta['aussi'] as List?) ?? const []) '$d'];
  void ajouterLe(DateTime d) {
    final vieux = ymd(DateTime(d.year, d.month, d.day - 60));
    meta['aussi'] = {for (final j in ajoutee) if (j.compareTo(vieux) >= 0) j, ymd(d)}.toList()..sort();
  }

  /// Est-elle attendue ce jour-là ? `kids` dit si la semaine est une semaine avec les
  /// enfants : certaines tâches s'arrêtent alors le vendredi, d'autres ne viennent pas du tout.
  /// Un thème choisi pour ce jour-là (themes.dart), ou ce jour ajouté, la fait venir même hors de ses jours.
  bool dueOn(DateTime d, {bool kids = false}) {
    if (skippedOn(d) && !doneDay(d)) return false;
    if (repeats && (ajoutee.contains(ymd(d)) || themesPoses(d).isNotEmpty)) return true;
    switch (repeat) {
      case 'jours':
        return (kids && splitsOnKids ? repeatKidDays : repeatDays).contains(d.weekday);
      case 'mois':
        final from = repeatFrom;
        final last = DateTime(d.year, d.month + 1, 0).day;
        return d.day == (from.day > last ? last : from.day);
      case 'an':
        final from = repeatFrom;
        final last = DateTime(d.year, from.month + 1, 0).day;
        return d.month == from.month && d.day == (from.day > last ? last : from.day);
      case 'dates':
        return repeatDates.contains(ymd(d));
    }
    return false;
  }

  bool doneDay(DateTime d) => doneDays.contains(ymd(d));

  /// Une sous-tâche est-elle cochée ce jour-là ? Une tâche qui revient repart de zéro chaque
  /// jour : ce qui a été coché hier ne l'est plus aujourd'hui, sans rien réécrire.
  bool subDoneOn(Sub s, DateTime d) =>
      s.done &&
      (!repeats ||
          (s.doneAt != null &&
              ymd(DateTime.fromMillisecondsSinceEpoch(s.doneAt!)) == ymd(d)));
  int subsDoneOn(DateTime d) => subs.where((s) => subDoneOn(s, d)).length;

  // ---- Ce qu'on compte en cochant ----
  // Certaines tâches ne se cochent pas d'un simple oui : il faut dire combien. Le micro-
  // trottoir compte des approches, les maximes et les vidéos comptent ce qui est sorti.

  /// L'unité demandée en cochant (« approches », « maximes », « vidéos »). Vide : rien à compter.
  String get countUnit => '${meta['compte'] ?? ''}';
  bool get counts => countUnit.isNotEmpty;

  /// « 1 maxime », « 6 maximes » : l'unité s'accorde avec le nombre.
  String countSay(int n) => '$n ${n == 1 ? singular(countUnit) : countUnit}';

  /// « Combien de maximes », « Combien d'approches » : la question posée en cochant.
  String get countAsk =>
      'Combien ${RegExp('^[aeiouyhâàéèêëîïôûü]', caseSensitive: false).hasMatch(countUnit) ? 'd\'' : 'de '}$countUnit';

  /// Ce qu'il vise chaque jour, 0 si elle n'a pas de cible. Avec des sous-tâches (les vidéos
  /// du jour), la cible est leur nombre : trois vidéos posées, trois à sortir.
  int get countGoal =>
      subs.isNotEmpty ? subs.length : (meta['cible'] as num?)?.toInt() ?? 0;

  /// Ce qui a été compté, par jour (aaaa-mm-jj → nombre).
  Map<String, int> get counted => {
        for (final e in ((meta['nombres'] as Map?) ?? const {}).entries)
          '${e.key}': (e.value as num).toInt()
      };
  int countOn(DateTime d) => counted[ymd(d)] ?? 0;

  /// Ce qu'il a noté sur une journée (ce qui a marché, ce qui a raté).
  Map<String, String> get dayNotes => {
        for (final e in ((meta['journal'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'
      };
  String noteOn(DateTime d) => dayNotes[ymd(d)] ?? '';

  // ---- Les tâches qui courent ----
  // Une tâche qui ne revient pas peut avoir une date limite : elle reste jusqu'à ce qu'elle
  // soit faite, et l'échéance se voit sur sa ligne. Une tâche qui revient, elle, est
  // éphémère : le jour passé ne se rattrape pas.

  /// La date avant laquelle elle doit être faite (aaaa-mm-jj) ; vide si elle ne court pas.
  String get deadline => '${meta['avant'] ?? ''}';
  bool get runs => deadline.length == 10 && !repeats;

  /// Jours restants avant l'échéance : 0 = c'est le dernier jour, négatif = dépassée.
  int daysLeft(DateTime from) =>
      dateOf(deadline).difference(DateTime(from.year, from.month, from.day)).inDays;

  /// « avant le 24 déc. », tel qu'on le lit sur la ligne.
  String get deadlineLabel {
    if (!runs) return '';
    final d = dateOf(deadline);
    return 'avant le ${d.day} ${shortMonths[d.month - 1]}';
  }

  /// En clair, pour la fiche et la ligne de la tâche.
  String get repeatLabel {
    switch (repeat) {
      case 'jours':
        const names = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
        String say(List<int> l) {
          final days = l.toList()..sort();
          if (days.isEmpty) return 'jamais';
          if (days.length == 7) return 'tous les jours';
          if (days.length == 5 && days.every((d) => d <= 5)) return 'du lundi au vendredi';
          return days.map((d) => names[d - 1]).join(', ');
        }

        if (!splitsOnKids) return say(repeatDays);
        return '${say(repeatDays)} sans les enfants, ${say(repeatKidDays)} avec';
      case 'mois':
        return 'le ${repeatFrom.day} de chaque mois';
      case 'an':
        return 'chaque année, le ${repeatFrom.day}/${repeatFrom.month}';
      case 'dates':
        return '${repeatDates.length} date${repeatDates.length > 1 ? 's' : ''} choisie${repeatDates.length > 1 ? 's' : ''}';
    }
    return '';
  }
}

/// Un élément récurrent de la semaine : bloc fixe à tenir, ou simple repère (contrainte enfants).
class Block {
  String id;
  String week; // a | b | * (les deux)
  List<int> days; // 1 = lundi … 7 = dimanche
  int start; // minutes depuis minuit
  int end;
  String label;
  bool fixed; // true = bloc à tenir, false = repère affiché seulement

  Block({
    required this.id,
    this.week = '*',
    List<int>? days,
    this.start = 540,
    this.end = 720,
    this.label = '',
    this.fixed = true,
  }) : days = days ?? [];

  factory Block.fromJson(Map<String, dynamic> j) => Block(
        id: j['id'] as String,
        week: (j['week'] ?? '*') as String,
        days: ((j['days'] ?? []) as List).map((e) => (e as num).toInt()).toList(),
        start: ((j['start'] ?? 0) as num).toInt(),
        end: ((j['end'] ?? 0) as num).toInt(),
        label: (j['label'] ?? '') as String,
        fixed: (j['fixed'] ?? true) as bool,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'week': week,
        'days': days,
        'start': start,
        'end': end,
        'label': label,
        'fixed': fixed,
      };
}

/// Les jours d'un bloc, dits simplement : « tous les jours », « lun. → ven. », « lun., mer., ven. ».
String daysSay(List<int> days) {
  const n = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  final d = days.toSet().toList()..sort();
  if (d.isEmpty) return 'aucun jour';
  if (d.length == 7) return 'tous les jours';
  if (d.length > 2 && d.last - d.first == d.length - 1) return '${n[d.first - 1]} → ${n[d.last - 1]}';
  return d.map((x) => n[x - 1]).join(', ');
}

/// Un bloc fixe à une date précise (éventuellement déplacé ou raccourci).
class Occ {
  final Block block;
  final String origDate; // date prévue au départ : sert d'identifiant avec le bloc
  final String date; // date réelle
  final int start;
  final int end;
  final bool moved;
  Occ(this.block, this.origDate, this.date, this.start, this.end, this.moved);

  String get key => '${block.id}|$origDate';
  int get startMs => dateOf(date).add(Duration(minutes: start)).millisecondsSinceEpoch;
}

class Schedule {
  int updatedAt;
  String anchor; // un lundi de semaine A
  String nameA;
  String nameB;
  List<Block> blocks;

  /// Dernière modification des blocs à la main (ms) : à la fusion, le côté qui les a touchés
  /// en dernier garde les siens, même si l'autre a bougé autre chose depuis.
  int blocksAt;

  /// Dates ponctuelles : {id, date, start, label, blockId, cutEnd}. Un rappel est une date
  /// avec `rappel: true`, `done` et `at` (instant de la dernière modification).
  /// `blockId` est le bloc raccourci ce jour-là, `cutEnd` l'heure choisie (minutes) ou null.
  List<Map<String, dynamic>> events;

  /// Blocs déplacés pour un entretien : {key, toDate, toStart}. Un `toDate` vide retire le bloc
  /// ce jour-là seulement.
  List<Map<String, dynamic>> moves;

  /// Appuis sur « J'y suis » : clé du bloc → heure de l'appui (ms).
  Map<String, int> checks;

  String? reviewedOn; // dimanche de la dernière revue faite
  List<String> sprints; // sprints créés : le lundi de chaque semaine
  int since; // les blocs commencés avant cet instant ne sont pas comptés
  Map<String, int> coef; // ancien barème des sprints, gardé tel quel dans le fichier
  Map<String, int> typePts; // le barème : points par unité, par type de tâche
  int typesAt; // dernier réglage du barème (ms) : à la fusion, le plus récent gagne
  Map<String, int> targets; // cible de points corrigée à la main, par sprint
  int targetKids; // cible d'une semaine avec enfants
  int targetFree; // cible d'une semaine sans enfants
  List<int> spent; // jetons bonus dépensés : l'instant de chaque dépense (ms)
  bool hasPoints; // faux si le fichier lu ne connaissait pas encore les points

  /// Sprints clôturés : lundi → bilan figé (`closedAt`, cible, points, listes, textes).
  /// Un sprint rouvert ne garde que `reopenedAt`. `at` date la dernière décision.
  Map<String, Map<String, dynamic>> closures;

  Schedule({
    this.updatedAt = 0,
    this.anchor = '2026-01-05',
    this.nameA = 'Semaine A',
    this.nameB = 'Semaine B',
    List<Block>? blocks,
    this.blocksAt = 0,
    List<Map<String, dynamic>>? events,
    List<Map<String, dynamic>>? moves,
    Map<String, int>? checks,
    this.reviewedOn,
    this.since = 0,
    List<String>? sprints,
    Map<String, int>? coef,
    Map<String, int>? types,
    this.typesAt = 0,
    Map<String, int>? targets,
    this.targetKids = 70,
    this.targetFree = 90,
    List<int>? spent,
    this.hasPoints = true,
    Map<String, Map<String, dynamic>>? closures,
  })  : spent = spent ?? [],
        closures = closures ?? {},
        coef = {for (final k in kinds.entries) k.key: coef?[k.key] ?? k.value.$3},
        typePts = {for (final k in pointTypes.entries) k.key: types?[k.key] ?? k.value.$3},
        targets = targets ?? {},
        blocks = blocks ?? [],
        sprints = sprints ?? [],
        events = events ?? [],
        moves = moves ?? [],
        checks = checks ?? {};

  static List<Map<String, dynamic>> _maps(dynamic v) =>
      ((v ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  factory Schedule.fromJson(Map<String, dynamic> j) => Schedule(
        updatedAt: ((j['updatedAt'] ?? 0) as num).toInt(),
        anchor: (j['anchor'] ?? '2026-01-05') as String,
        nameA: (j['nameA'] ?? 'Semaine A') as String,
        nameB: (j['nameB'] ?? 'Semaine B') as String,
        blocks: ((j['blocks'] ?? []) as List)
            .map((e) => Block.fromJson(e as Map<String, dynamic>))
            .toList(),
        blocksAt: ((j['blocksAt'] ?? 0) as num).toInt(),
        events: _maps(j['events']),
        moves: _maps(j['moves']),
        checks: ((j['checks'] ?? {}) as Map)
            .map((k, v) => MapEntry('$k', (v as num).toInt())),
        reviewedOn: j['reviewedOn'] as String?,
        since: ((j['since'] ?? 0) as num).toInt(),
        sprints: ((j['sprints'] ?? []) as List).map((e) => '$e').toList(),
        coef: _ints(j['points']?['coef']),
        types: _ints(j['points']?['types']),
        typesAt: ((j['points']?['typesAt'] ?? 0) as num).toInt(),
        targets: _ints(j['points']?['targets']),
        targetKids: ((j['points']?['kids'] ?? 70) as num).toInt(),
        targetFree: ((j['points']?['free'] ?? 90) as num).toInt(),
        spent: [for (final x in (j['points']?['spent'] ?? []) as List) (x as num).toInt()],
        hasPoints: j['points'] != null,
        closures: ((j['closures'] ?? {}) as Map)
            .map((k, v) => MapEntry('$k', Map<String, dynamic>.from(v as Map))),
      );

  static Map<String, int> _ints(dynamic v) =>
      ((v ?? {}) as Map).map((k, x) => MapEntry('$k', (x as num).toInt()));

  Map<String, dynamic> toJson() => {
        'updatedAt': updatedAt,
        'anchor': anchor,
        'nameA': nameA,
        'nameB': nameB,
        'blocks': (blocks.toList()..sort((a, b) => a.id.compareTo(b.id)))
            .map((b) => b.toJson())
            .toList(),
        if (blocksAt > 0) 'blocksAt': blocksAt,
        'events': events,
        'moves': moves.toList()..sort((a, b) => '${a['key']}'.compareTo('${b['key']}')),
        'checks': Map.fromEntries(
            checks.entries.toList()..sort((a, b) => a.key.compareTo(b.key))),
        'reviewedOn': reviewedOn,
        'since': since,
        'sprints': sprints.toList()..sort(),
        'points': {
          'coef': {for (final k in kinds.keys) k: coef[k]},
          'types': {for (final k in pointTypes.keys) k: typePts[k]},
          'typesAt': typesAt,
          'targets': Map.fromEntries(
              targets.entries.toList()..sort((a, b) => a.key.compareTo(b.key))),
          'kids': targetKids,
          'free': targetFree,
          'spent': spent.toList()..sort(),
        },
        if (closures.isNotEmpty)
          'closures': Map.fromEntries(
              closures.entries.toList()..sort((a, b) => a.key.compareTo(b.key))),
      };

  static DateTime mondayOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  String weekOf(DateTime d) {
    final a = mondayOf(dateOf(anchor));
    final m = mondayOf(d);
    final w = (DateTime.utc(m.year, m.month, m.day)
                .difference(DateTime.utc(a.year, a.month, a.day))
                .inDays /
            7)
        .round();
    return w.isEven ? 'a' : 'b';
  }

  String nameOf(String w) => w == 'a' ? nameA : nameB;

  bool _on(Block b, DateTime day) =>
      (b.week == '*' || b.week == weekOf(day)) && b.days.contains(day.weekday);

  /// Les blocs fixes d'un jour, déplacements et dates ponctuelles appliqués.
  List<Occ> occs(DateTime day) {
    final d = ymd(day);
    final out = <Occ>[];
    int cut(Block b, int end) {
      for (final e in events) {
        if ((e['date0'] ?? e['date']) == d && e['blockId'] == b.id && e['cutEnd'] != null) {
          final c = (e['cutEnd'] as num).toInt();
          if (c < end) return c;
        }
      }
      return end;
    }

    for (final b in blocks.where((b) => b.fixed && _on(b, day))) {
      if (moves.any((m) => m['key'] == '${b.id}|$d')) continue;
      final end = cut(b, b.end);
      if (end > b.start) out.add(Occ(b, d, d, b.start, end, false));
    }
    for (final m in moves.where((m) => m['toDate'] == d)) {
      final parts = (m['key'] as String).split('|');
      final b = blocks.where((b) => b.id == parts[0]).firstOrNull;
      if (b == null) continue;
      final s = (m['toStart'] as num).toInt();
      // Sa durée d'origine, sauf s'il avait été raccourci ce jour-là.
      out.add(Occ(b, parts[1], d, s, s + ((m['duree'] as num?)?.toInt() ?? b.end - b.start), true));
    }
    return out..sort((a, b) => a.start.compareTo(b.start));
  }

  /// L'heure des blocs de ce jour qu'il a mis un autre jour : leur place en creux.
  List<int> partis(DateTime day) => [
        for (final b in blocks)
          if (b.fixed &&
              _on(b, day) &&
              moves.any((m) => m['key'] == '${b.id}|${ymd(day)}' && !const ['', null].contains(m['toDate']) && m['toDate'] != ymd(day)))
            b.start
      ];

  /// Les repères d'un jour (contraintes enfants) : affichés, jamais comptés.
  List<Block> hints(DateTime day) =>
      blocks.where((b) => !b.fixed && _on(b, day)).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  /// Les dates d'un jour ; une date retirée (`retire`) ne se montre plus.
  List<Map<String, dynamic>> eventsOn(DateTime day) =>
      datesOn(day).where((e) => e['retire'] != true).toList();

  /// Les mêmes, avec celles qu'il a retirées, et celles qu'il a mises un autre jour (`date0` : d'où elles viennent),
  /// comme retirées elles aussi.
  List<Map<String, dynamic>> datesOn(DateTime day) {
    final d = ymd(day);
    return [
      for (final e in events)
        if (e['tag'] != true && e['rappel'] != true)
          if (e['date'] == d)
            e
          else if (e['date0'] == d)
            {...e, 'retire': true, 'start': e['start0'] ?? e['start']}
    ];
  }

  /// Les rappels d'un jour, par heure : des dates marquées `rappel`, montrées comme un repère
  /// à cocher (`done`) et non comme un créneau. Supprimé = `deleted`, sans date.
  List<Map<String, dynamic>> remindersOn(DateTime day) => events
      .where((e) =>
          e['rappel'] == true &&
          e['deleted'] != true &&
          e['sante'] == null &&
          reminderOccursOn(e, day))
      .toList()
    ..sort((a, b) => (a['start'] as num).compareTo(b['start'] as num));

  /// Libellé d'un bloc ce jour-là : une date « étiquette » (`tag`) rattachée au bloc le
  /// précise (la salle de la répétition, par exemple) sans ajouter de case à l'agenda.
  String labelOf(Occ o) {
    for (final e in events) {
      if (e['tag'] == true && e['date'] == o.origDate && e['blockId'] == o.block.id) {
        return '${e['label']}';
      }
    }
    return o.block.label;
  }

  /// tenu | manque | ouvert (dans les 15 premières minutes) | attente (pas encore l'heure)
  /// | hors (bloc d'avant la mise en place, non compté).
  String statusOf(Occ o) {
    const grace = 15 * 60000;
    final c = checks[o.key];
    if (c != null && c <= o.startMs + grace) return 'tenu';
    if (o.startMs < since) return 'hors';
    final now = nowMs();
    if (now < o.startMs) return 'attente';
    return now <= o.startMs + grace ? 'ouvert' : 'manque';
  }

  /// Compte de la semaine qui commence ce lundi : (tenus, prévus).
  (int, int) count(DateTime monday) {
    var held = 0, planned = 0;
    for (var i = 0; i < 7; i++) {
      for (final o in occs(DateTime(monday.year, monday.month, monday.day + i))) {
        final st = statusOf(o);
        if (st == 'hors') continue;
        planned++;
        if (st == 'tenu') held++;
      }
    }
    return (held, planned);
  }
}

class Doc {
  List<Task> tasks;
  Schedule schedule;
  Doc(this.tasks, this.schedule);

  factory Doc.fromJson(Map<String, dynamic> j) => Doc(
        ((j['tasks'] ?? []) as List)
            .map((e) => Task.fromJson(e as Map<String, dynamic>))
            .toList(),
        Schedule.fromJson((j['schedule'] ?? <String, dynamic>{}) as Map<String, dynamic>),
      );

  String encode() => const JsonEncoder.withIndent(' ').convert({
        'version': 2,
        'tasks': (tasks.toList()..sort((a, b) => a.id.compareTo(b.id)))
            .map((t) => t.toJson())
            .toList(),
        'schedule': schedule.toJson(),
      });
}
