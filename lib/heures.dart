// La journée, heure par heure : les tâches du jour et l'agenda ne font qu'un. Une tâche a une heure (posée
// ce jour-là, habituelle, ou dite par l'agenda) et une durée ; une ligne d'agenda qui nomme une tâche du
// jour lui donne la sienne et s'efface, pour ne rien lire deux fois. On sait alors combien il y a de
// travail effectif dans la journée, et on peut la décaler d'un bloc.
// Même logique au bureau (bureau/src/lib/heures.js), à faire évoluer ensemble.
import 'dart:math';

import 'icones.dart';
import 'models.dart';
import 'themes.dart';
import 'types.dart';
import 'ui.dart' show cap, hm;
import 'widget.dart';

/// Une journée pleine : huit heures de travail effectif, sans le sport, le café ni les pauses.
const journeePleine = 8 * 60;

/// Une ligne d'agenda sans fin dure jusqu'à la suivante, mais pas plus.
const _dureeMax = 3 * 60;

extension Heures on Task {
  /// Les heures posées jour par jour (aaaa-mm-jj → minutes).
  Map<String, int> get heures => {
        for (final e in ((meta['heures'] as Map?) ?? const {}).entries)
          if (e.value is num) '${e.key}': (e.value as num).toInt()
      };

  /// L'heure habituelle d'une tâche qui revient ; null si elle n'en a pas.
  int? get heure => repeats ? (meta['heure'] as num?)?.toInt() : null;

  /// L'heure qu'il lui a donnée pour ce jour-là : celle du jour, sinon l'habituelle.
  int? heureLe(DateTime d) => heures[ymd(d)] ?? heure;

  /// La durée qu'il lui a donnée, en minutes.
  int? get duree => (meta['duree'] as num?)?.toInt();

  /// Compte-t-elle dans les huit heures ? Ce qu'il a choisi, sinon : la mission, le contenu et Destiny,
  /// oui ; le personnel, le sport, le ménage, non.
  bool get travail => meta['travail'] is bool
      ? meta['travail'] as bool
      : const {'Mission', 'Contenu', 'Destiny'}.contains(cat) && !_repos.contains(lookOf(this));
}

/// Les sujets qui ne sont pas du travail.
const _repos = {
  'sport', 'repas', 'sommeil', 'reveil', 'lecture', 'telephone', 'physique', 'mentale', 'famille', 'medical',
  'menage', 'linge', 'trajet', 'drague', 'achat', 'installation', 'rappel', 'evenement',
};
final _pause = RegExp(r'\b(temps libre|pause|cafe|detente|repos|sieste|douche)\b');

enum Sorte { tache, bloc, date, google, rappel, repere }

/// Une ligne de la journée.
class Ligne {
  final Sorte sorte;
  final String cle, nom;

  /// En minutes. Null : pas encore placée ; -1 : toute la journée ; -2 : un rappel d'un jour d'avant.
  final int? debut;
  final int duree;
  final String detail; // ce qui se lit en petit dessous
  final Task? tache;
  final Occ? bloc; // le bloc fixe, ou celui qui donne son heure à la tâche
  final Map<String, dynamic>? fiche; // la date, le rappel ou l'événement Google
  final bool faite, travail;

  /// Un rendez-vous, un rappel : son heure ne dépend pas de lui, « Décaler » n'y touche pas.
  final bool fixe;

  /// Du temps libre : une journée décalée le grignote d'abord.
  final bool libre;
  final int rang; // l'ordre, à la même heure

  const Ligne(this.sorte, this.cle, this.nom, this.debut, this.duree,
      {this.detail = '',
      this.tache,
      this.bloc,
      this.fiche,
      this.faite = false,
      this.travail = false,
      this.fixe = false,
      this.libre = false,
      this.rang = 0});

  /// La même, à une autre heure.
  Ligne a(int debut) => Ligne(sorte, cle, nom, debut, duree,
      detail: detail, tache: tache, bloc: bloc, fiche: fiche, faite: faite, travail: travail, fixe: fixe,
      libre: libre, rang: rang);

  bool get placee => debut != null && debut! >= 0;

  /// Jour de l'an, congés : rien à y faire. Elle se lit en haut de l'écran, jamais dans la liste.
  bool get entiere => debut == -1;
  int get fin => (debut ?? 0) + duree;

  /// Se coche-t-elle ? Un repère et une journée entière se lisent, c'est tout.
  bool get secoche => sorte != Sorte.repere && !entiere;

  /// L'icône à montrer (icones.dart).
  String get sujet => switch (sorte) {
        Sorte.tache => lookOf(tache!),
        Sorte.google => eventKey('${fiche!['t']}'),
        _ => guessLook(nom) ?? guessLook(detail) ?? (sorte == Sorte.bloc ? 'mission' : 'evenement'),
      };
}

// ---- Les noms : qui parle de quoi ----

const _petits = {
  'de', 'du', 'des', 'd', 'la', 'le', 'les', 'l', 'un', 'une', 'et', 'en', 'a', 'au', 'aux', 'puis', 'pour',
  'avec', 'sur', 'dans',
};

/// Les mots qui comptent d'un texte : sans accents, sans pluriel, sans petits mots. Retenus : la journée se
/// recompose à chaque changement, et quatorze fois pour le widget.
List<String> motsDe(String s) => _mots[s] ??= [
      for (final w in sansAccents(s).split(RegExp(r'[^a-z0-9]+')))
        if (w.isNotEmpty && !_petits.contains(w)) w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w
    ];

final _mots = <String, List<String>>{};
final _lus = <String, List<(int?, String)>>{};

final _aHeure = RegExp(r'^(\d{1,2}) ?h ?(\d{2})?\s+(?=\S)');
final _minutes = RegExp(r'^\d+ ?min\b');

/// Ce que dit une ligne d'agenda, morceau par morceau : « Réveil · 7 h 30 story et prospects » en a deux,
/// le second avec son heure à lui. « 15 min d'échauffement » n'est qu'un détail.
List<(int?, String)> _morceaux(String nom) => _lus[nom] ??= [
      for (final m in nom.replaceAll('\u00a0', ' ').split('·').map((x) => sansEmoji(x.trim())))
        if (m.isNotEmpty && !_minutes.hasMatch(m))
          () {
            final h = _aHeure.firstMatch(m);
            return h == null
                ? (null as int?, m)
                : (int.parse(h[1]!) * 60 + int.parse(h[2] ?? '0'), m.substring(h.end));
          }()
    ];

/// Où le nom de la tâche se lit dans la ligne : (place, son heure à elle s'il y en a une). `large` : son
/// premier mot en tête d'un morceau suffit (« Trame courte » est la trame YouTube, qui revient).
(int, int?)? _nommee(String ligne, Task t, {bool large = false}) {
  final nom = motsDe(sansEmoji(t.title).split('·').first);
  if (nom.isEmpty) return null;
  for (final (i, (heure, m)) in _morceaux(ligne).indexed) {
    final mots = motsDe(m);
    final ok = large ? nom.first.length > 3 && mots.firstOrNull == nom.first : nom.every(mots.contains);
    if (ok) return (i * 100 + mots.indexOf(nom.first), heure);
  }
  return null;
}

/// Une ligne d'agenda sans tâche est-elle du travail ? Un sujet de travail quelque part, oui ; une pause, le
/// sport ou la lecture en tête, non. Sans rien de reconnu, `sinon` : un bloc fixe en est, une date non.
bool travailDit(String nom, {bool sinon = true}) {
  final l = [for (final (h, m) in _morceaux(nom)) if (h == null) m];
  final sujets = [for (final m in l) guessLook(m)];
  if (sujets.any((k) => k != null && !_repos.contains(k))) return true;
  if (l.isEmpty || _repos.contains(sujets.first) || _pause.hasMatch(sansAccents(l.first))) return false;
  return sinon;
}

/// Une ligne d'agenda se lit comme une tâche : son nom, puis ses détails en petit. Ce qui a son heure à lui
/// (« 7 h 30 story ») n'y est pas quand une tâche l'a pris.
(String, String) nomEtDetail(String nom, {bool sansHeures = false}) {
  final l = [for (final (h, m) in _morceaux(nom)) if (h == null) m else if (!sansHeures) '${hm(h)} $m'];
  return l.isEmpty ? (sansEmoji(nom), '') : (cap(l.first), l.skip(1).join(' · '));
}

/// Un rendez-vous avec d'autres (une répétition, un spectacle, un entretien, le médecin) ne se décale pas.
bool _rendezVous(String nom) {
  final l = _morceaux(nom);
  final g = l.isEmpty ? null : eventGenre(l.first.$2).genre;
  return g != null && g != 'appel';
}

// ---- La journée ----

/// Tout ce que porte un jour, fait ou pas, dans l'ordre des heures ; en tête, ce qui n'en a pas encore.
/// `restent` : les tâches à faire ce jour-là ; `faites` et `retirees` (« pas aujourd'hui ») gardent leur
/// ligne d'agenda pour elles, sinon elle reviendrait. `cochees` : les lignes d'agenda cochées.
List<Ligne> composerJour(
  DateTime d, {
  required Schedule agenda,
  required List<Task> restent,
  List<Task> faites = const [],
  List<Task> retirees = const [],
  List<Map<String, dynamic>> google = const [],
  List<Map<String, dynamic>> rappels = const [],
  Set<String> cochees = const {},
}) {
  final jour = ymd(d);
  final brut = <_Brut>[
    for (final o in agenda.occs(d))
      _Brut('b:${o.key}', agenda.labelOf(o), o.start, o.moved && o.origDate == jour ? o.block.start : o.start,
          duree: o.end - o.start, bloc: o, venu: o.origDate != jour),
    for (final e in agenda.datesOn(d))
      _Brut('e:${e['id']}', '${e['label']}', (e['start'] as num).toInt(),
          ((e['start0'] ?? e['start']) as num).toInt(),
          duree: (e['duree'] as num?)?.toInt(), date: e, venu: e['date'] == jour && e['date0'] != null),
  ]..sort((a, b) => a.origine.compareTo(b.origine));
  // Une date n'a pas de fin : elle dure jusqu'à la ligne suivante, là où l'agenda les avait mises. Ce qui est parti
  // ailleurs compte encore, ce qui vient d'un autre jour ne compte pas : les autres lignes ne changent pas de durée.
  final bornes = [for (final x in brut) if (!x.venu) x.origine, ...agenda.partis(d)];
  int duree(_Brut x) {
    if (x.duree != null) return x.duree!;
    final suite = [for (final o in bornes) if (o > x.origine) o];
    return suite.isEmpty ? 60 : min(_dureeMax, suite.reduce(min) - x.origine);
  }

  // Qui est nommé où : le nom entier d'abord, puis le premier mot pour ce qui revient.
  final toutes = [...restent, ...faites, ...retirees];
  final dites = <String, ({int debut, int duree, int rang, Occ? bloc})>{};
  final prises = <_Brut, List<(Task, int)>>{};
  final placees = <String>{};
  for (final large in [false, true]) {
    for (final t in toutes) {
      if (placees.contains(t.id) || (large && !t.repeats)) continue;
      for (final x in brut) {
        final n = _nommee(x.nom, t, large: large);
        if (n == null) continue;
        final (place, heure) = n;
        // Retirée, elle ne garde que l'heure écrite pour une autre : « 7 h 30 story » reste à 7 h 30.
        if (x.retiree && heure == null) continue;
        placees.add(t.id);
        if (heure != null) {
          x.heuresPrises = true;
          dites[t.id] = (debut: heure, duree: 30, rang: place, bloc: null);
        } else {
          (prises[x] ??= []).add((t, place));
        }
        break;
      }
    }
  }
  for (final MapEntry(key: x, value: l) in prises.entries) {
    // « Relance pro puis révision IT » : l'une après l'autre, à parts égales.
    final la = [for (final y in l) if (!retirees.contains(y.$1)) y]..sort((a, b) => a.$2.compareTo(b.$2));
    if (la.isEmpty) continue;
    final part = max(15, duree(x) ~/ la.length ~/ 15 * 15);
    for (final (i, (t, place)) in la.indexed) {
      dites[t.id] = (debut: x.debut + i * part, duree: part, rang: place, bloc: x.bloc);
    }
  }

  Ligne tache(Task t, bool faite) {
    final dit = dites[t.id];
    final long = ((t.meta['durees'] as Map?)?[jour] as num?)?.toInt() ?? t.duree ?? dit?.duree ?? (t.call ? 30 : 60);
    var debut = t.heureLe(d) ?? dit?.debut;
    // Faite sans avoir eu d'heure : celle où elle a été cochée.
    if (debut == null && faite && !t.repeats && t.doneAt != null) {
      final x = DateTime.fromMillisecondsSinceEpoch(t.doneAt!);
      debut = max(0, x.hour * 60 + x.minute - long);
    }
    return Ligne(Sorte.tache, 't:${t.id}', t.title, debut, long,
        tache: t, bloc: dit?.bloc, faite: faite, travail: t.travail, rang: 1000 + t.prio * 1000 + (dit?.rang ?? 900));
  }

  Ligne ligne(_Brut x) {
    final (nom, detail) = nomEtDetail(x.nom, sansHeures: x.heuresPrises);
    final travail = x.date?['travail'] is bool
        ? x.date!['travail'] as bool
        : travailDit(x.nom, sinon: x.bloc != null);
    return Ligne(x.bloc != null ? Sorte.bloc : Sorte.date, x.cle, nom, x.debut, duree(x),
        detail: detail,
        bloc: x.bloc,
        fiche: x.date,
        faite: cochees.contains(x.cle) || (x.bloc != null && agenda.statusOf(x.bloc!) == 'tenu'),
        travail: travail,
        fixe: _rendezVous(x.nom),
        libre: !travail && _pause.hasMatch(sansAccents(x.nom)));
  }

  Ligne evenement(Map<String, dynamic> e) {
    final cle = cleGoogle(e, jour), entier = e['j'] == true;
    final debut = (e['s'] as num).toInt();
    return Ligne(Sorte.google, cle, eventGenre('${e['t']}').name, entier ? -1 : debut,
        entier ? 0 : max(0, (e['e'] as num).toInt() - debut),
        fiche: e,
        faite: cochees.contains(cle),
        travail: !entier && !_repos.contains(eventKey('${e['t']}')),
        fixe: true);
  }

  final out = [
    for (final t in restent) tache(t, false),
    for (final t in faites) tache(t, true),
    for (final x in brut)
      if (!prises.containsKey(x) && !x.retiree) ligne(x),
    for (final e in google) evenement(e),
    for (final b in agenda.hints(d))
      Ligne(Sorte.repere, 'h:${b.id}', sansEmoji(b.label), b.start, 0,
          bloc: Occ(b, jour, jour, b.start, b.start, false), fixe: true),
    for (final e in rappels)
      Ligne(Sorte.rappel, 'r:${e['id']}', '${e['label']}',
          '${e['date']}'.compareTo(jour) < 0 && '${e['repeat'] ?? ''}'.isEmpty ? -2 : (e['start'] as num).toInt(), 0,
          fiche: e, faite: e['done'] == true, fixe: true, rang: 9000),
  ];
  // Les retards, puis ce qui reste à placer, puis la journée entière, puis les heures.
  int place(Ligne x) => x.debut == -2 ? -4 : (x.debut ?? -3);
  return out
    ..sort((a, b) {
      final h = place(a).compareTo(place(b));
      return h != 0 ? h : a.rang.compareTo(b.rang);
    });
}

/// Ce qui désigne un événement Google ce jour-là : une série en a un par jour.
String cleGoogle(Map<String, dynamic> e, String jour) => 'g:${e['a']}|${e['u']}|$jour|${e['s']}';

/// Une ligne d'agenda avant de savoir si une tâche prend sa place.
class _Brut {
  final String cle, nom;
  final int debut, origine;
  final int? duree;
  final Occ? bloc;
  final Map<String, dynamic>? date;
  final bool venu; // il vient d'un autre jour
  bool heuresPrises = false; // une tâche a pris son « 7 h 30 … »
  bool get retiree => date?['retire'] == true;
  _Brut(this.cle, this.nom, this.debut, this.origine, {this.duree, this.bloc, this.date, this.venu = false});
}

// ---- Les huit heures ----

/// Le travail d'une journée, en morceaux (début, fin, fait) : deux choses en même temps ne comptent qu'une fois.
List<(int, int, bool)> travailDe(List<Ligne> l) {
  final t = [for (final x in l) if (x.travail && x.placee && x.duree > 0) x];
  final bords = {for (final x in t) ...[x.debut!, x.fin]}.toList()..sort();
  final out = <(int, int, bool)>[];
  for (var i = 0; i + 1 < bords.length; i++) {
    final a = bords[i], b = bords[i + 1];
    final la = [for (final x in t) if (x.debut! <= a && x.fin >= b) x];
    if (la.isEmpty) continue;
    final fait = la.every((x) => x.faite);
    if (out.isNotEmpty && out.last.$2 == a && out.last.$3 == fait) {
      out.last = (out.last.$1, b, fait);
    } else {
      out.add((a, b, fait));
    }
  }
  return out;
}

/// Les minutes de travail effectif de la journée, faites et à faire. Ce qui n'a pas d'heure n'y est pas
/// encore ; ce qui a été fait sans en avoir compte quand même.
int minutesDeTravail(List<Ligne> l) =>
    travailDe(l).fold(0, (n, x) => n + x.$2 - x.$1) +
    l.where((x) => x.travail && x.faite && x.debut == null).fold(0, (n, x) => n + x.duree);

/// L'heure où finit le travail ; null s'il n'y en a pas.
int? finDuTravail(List<Ligne> l) => travailDe(l).lastOrNull?.$2;

// ---- Décaler ----

/// Ce que « Décaler » peut bouger, dans l'ordre : ni les rendez-vous, ni ce qui est fait.
List<Ligne> _mobiles(List<Ligne> l) => [
      for (final x in l)
        if (x.placee && !x.faite && !x.fixe && const {Sorte.tache, Sorte.bloc, Sorte.date}.contains(x.sorte)) x
    ];

/// Par quoi commence ce qui reste de la journée : le premier travail pas encore fait.
Ligne? premiereDe(List<Ligne> l) {
  final m = _mobiles(l);
  return m.where((x) => x.travail).firstOrNull ?? m.firstOrNull;
}

/// Commencer à [h] : tout ce qui reste glisse d'autant. Le temps libre se laisse grignoter, un rendez-vous
/// se contourne, et la soirée (lecture, coucher) ne bouge pas. Rend les nouvelles heures, par clé.
Map<String, int> decaler(List<Ligne> l, int h) {
  final premiere = premiereDe(l);
  if (premiere == null || premiere.debut == h) return {};
  var ecart = h - premiere.debut!;
  final fixes = [for (final x in l) if (x.fixe && x.placee && x.duree > 0) x];
  final out = <String, int>{};
  for (final x in _mobiles(l)) {
    if (x.debut! < premiere.debut! || (!x.travail && x.debut! >= 20 * 60)) continue;
    var n = x.debut! + ecart;
    if (ecart > 0) {
      for (final f in fixes) {
        final avant = x.debut! < f.fin && f.debut! < x.fin; // déjà en même temps : c'était voulu
        if (avant || n >= f.fin || f.debut! >= n + x.duree) continue;
        ecart += f.fin - n;
        n = f.fin;
      }
    }
    n = n.clamp(0, 23 * 60 + 30);
    if (n != x.debut) out[x.cle] = n;
    if (ecart > 0 && x.libre) ecart = max(0, ecart - x.duree);
  }
  return out;
}

/// La journée telle qu'elle serait avec ces heures-là : de quoi montrer avant de décider.
List<Ligne> avecHeures(List<Ligne> l, Map<String, int> heures) =>
    [for (final x in l) heures.containsKey(x.cle) ? x.a(heures[x.cle]!) : x]
      ..sort((a, b) => (a.debut ?? -3).compareTo(b.debut ?? -3));

/// La prochaine heure pleine où rien n'est prévu ; à défaut, la prochaine heure pleine.
int heureLibre(List<Ligne> l, DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final debut = ymd(d) == ymd(n) ? min(23, n.hour + 1) : 9;
  for (var h = debut; h <= 21; h++) {
    if (!l.any((x) => x.placee && !x.faite && x.debut! < (h + 1) * 60 && max(x.fin, x.debut! + 1) > h * 60)) {
      return h * 60;
    }
  }
  return debut * 60;
}

/// Les lignes placées d'une grille horaire, avec leur retrait : celle qui commence pendant une autre se pose
/// un cran plus loin, pour qu'on voie encore celle du dessous.
List<(Ligne, int)> retraits(List<Ligne> l) {
  final out = <(Ligne, int)>[];
  for (final x in l.where((x) => x.placee && x.duree > 0).toList()
    ..sort((a, b) => a.debut != b.debut ? a.debut!.compareTo(b.debut!) : b.duree.compareTo(a.duree))) {
    final la = {for (final (y, n) in out) if (y.fin > x.debut!) n};
    var n = 0;
    while (la.contains(n)) {
      n++;
    }
    out.add((x, n));
  }
  return out;
}

bool etirable(Ligne x) => x.placee && !x.faite && !x.fixe && x.duree > 0 &&
    const {Sorte.tache, Sorte.date, Sorte.bloc}.contains(x.sorte);

// ---- Jamais deux lignes à la même heure ----

/// Le réveil se fait avec ce qui l'accompagne : lui seul partage son heure.
bool _pousse(Ligne x) => etirable(x) && x.sujet != 'reveil';

/// La première heure, à partir de [h], où [minutes] tiennent sans toucher à un rendez-vous.
int _contourner(List<Ligne> fixes, int h, int minutes) {
  for (final f in fixes) {
    if (h < f.fin && h + minutes > f.debut!) h = f.fin;
  }
  return h;
}

List<Ligne> _rendezVousDe(List<Ligne> l) => [for (final y in l) if (y.placee && !y.faite && y.fixe && y.duree > 0) y];

/// Ce qui commençait à partir de [h] et se trouve encore là avant [fin] passe après, l'un derrière l'autre ;
/// un trou absorbe le décalage, un rendez-vous se contourne. Rend les nouvelles heures, et où tout finit.
(Map<String, int>, int) _suivre(List<Ligne> l, Ligne x, int h, int debut, int fin) {
  final fixes = _rendezVousDe(l), heures = <String, int>{};
  for (final y in l) {
    if (y.cle == x.cle || !_pousse(y) || y.debut! < h || y.fin <= debut) continue;
    if (y.debut! >= fin) break;
    heures[y.cle] = fin = _contourner(fixes, fin, y.duree);
    fin += y.duree;
  }
  return (heures, fin);
}

/// Poser [x] à [h] : ce qui s'y trouve passe après, et la suite glisse tant qu'il le faut. Si quelque chose est
/// déjà commencé à cette heure-là, ou si c'est un rendez-vous, [x] vient juste derrière. Rend l'heure qu'elle
/// prend vraiment, et celles des lignes qu'elle pousse. Un rappel n'occupe rien : il ne pousse personne.
({int heure, Map<String, int> suite}) poser(List<Ligne> l, Ligne x, int h, {int? duree}) {
  final long = duree ?? x.duree;
  if (long == 0 || !const {Sorte.tache, Sorte.bloc, Sorte.date}.contains(x.sorte)) return (heure: h, suite: const {});
  final avant = [
    ..._rendezVousDe(l),
    for (final y in l) if (_pousse(y) && !y.libre && y.debut! < h) y,
  ];
  var n = h;
  for (var i = 0; i < avant.length; i++) {
    for (final y in avant) {
      if (y.cle != x.cle && y.debut! <= n && n < y.fin) n = y.fin;
    }
  }
  const tard = 23 * 60 + 30;
  n = min(n, max(h, tard));
  final (suite, _) = _suivre(l, x, h, n, n + long);
  return (heure: n, suite: suite.map((k, v) => MapEntry(k, min(v, tard))));
}

/// Allonger une ligne : seul ce qui déborde pousse la suite.
/// null si le geste empiète sur un rendez-vous ou fait déborder la journée.
Map<String, int>? cascade(List<Ligne> lignes, Ligne x, int minutes) {
  if (!etirable(x) || minutes < 15 || x.debut! + minutes > 1440) return null;
  if (minutes <= x.duree) return {};
  final fin = x.debut! + minutes;
  if (_rendezVousDe(lignes).any((y) => y.debut! < fin && y.fin > x.fin)) return null;
  final (heures, bout) = _suivre(lignes, x, x.debut!, x.debut!, fin);
  return bout > 1440 ? null : heures;
}

/// Une tâche qui n'est pas encore dans ce jour, prête à y prendre son heure.
Ligne aPlacer(Task t, DateTime jour) => Ligne(
    Sorte.tache, 't:${t.id}', t.title, t.heureLe(jour), t.duree ?? (t.call ? 30 : 60),
    tache: t, travail: t.travail);

/// Où poser une ligne dans un autre jour : à [h], son heure à elle, si la place y est ; sinon à la première heure où
/// elle tient sans rien pousser. La journée est pleine : [h] quand même, et la suite se décale.
int _heureVoulue(List<Ligne> la, Ligne x, int? h, DateTime jour, DateTime? now) {
  final auj = now ?? DateTime.now();
  bool croise(Ligne y, int n) =>
      y.cle != x.cle && y.placee && !y.faite && y.duree > 0 && y.debut! < n + x.duree && y.fin > n;
  if (h != null) {
    final p = poser(la, x, h);
    if (p.heure == h && p.suite.isEmpty && !la.any((y) => y.fixe && croise(y, h))) return h;
  }
  for (var n = ymd(jour) == ymd(auj) ? auj.hour + 1 : 9; n <= 21; n++) {
    if (!la.any((y) => croise(y, n * 60))) return n * 60;
  }
  return h ?? heureLibre(la, jour, auj);
}

/// L'heure à proposer pour une tâche : celle qu'elle a déjà ce jour-là, sinon celle d'aujourd'hui si la place y est.
int heureProposee(List<Ligne> la, List<Ligne> auj, Task t, DateTime jour, [DateTime? now]) {
  int? dans(List<Ligne> l) => l.where((x) => x.cle == 't:${t.id}' && x.placee).firstOrNull?.debut;
  return dans(la) ?? _heureVoulue(la, aPlacer(t, jour), dans(auj), jour, now);
}

/// La même chose pour une ligne d'agenda qui change de jour.
int heureAilleurs(List<Ligne> la, Ligne x, DateTime jour, [DateTime? now]) =>
    _heureVoulue(la, x, x.placee ? x.debut : (x.fiche?['start'] as num?)?.toInt(), jour, now);

// ---- Échanger ----

/// Peut-elle laisser sa place à une autre ce jour-là ? Ni un rendez-vous, ni un rappel, ni ce qui est fait ; un appel
/// ou une échéance du jour y sont d'office.
bool echangeable(Ligne x, DateTime d) => !x.faite && !x.fixe && switch (x.sorte) {
      Sorte.tache => x.tache!.repeats || (!x.tache!.call && x.tache!.pickedOn == ymd(d) && !(x.tache!.runs && x.tache!.daysLeft(d) <= 0)),
      Sorte.bloc || Sorte.date => true,
      _ => false,
    };

/// Les deux changent-elles d'heure l'une avec l'autre ? Il faut que [y] ait la sienne ce jour-là (ailleurs, ce n'est que
/// son habitude), et qu'elle ne soit pas déjà passée : on n'envoie rien ce matin.
bool croisent(List<Ligne> la, Ligne x, Ligne y, DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  return x.placee &&
      y.placee &&
      la.any((z) => z.cle == y.cle) &&
      !(ymd(d) == ymd(n) && y.fin <= n.hour * 60 + n.minute && x.debut! > y.debut!);
}

/// [x] a pris la place d'une autre, qui durait [place] : seul ce qui en dépasse pousse la suite. Rien d'autre ne bouge,
/// même ce qui se chevauchait déjà.
Map<String, int> deborder(List<Ligne> la, Ligne x, int place) {
  if (x.duree <= place) return const {};
  final fin = x.debut! + place;
  return _suivre(la, x, fin, fin, x.fin).$1.map((k, v) => MapEntry(k, min(v, 23 * 60 + 30)));
}

/// Ce qui peut prendre la place de [x] : ce qui se refait, les activités de l'agenda (la musculation), puis le To do.
/// Ce qui a déjà son heure ce jour-là la garde ici : les deux échangent. [la] est la journée. Sans [x], tout ce qu'on
/// peut y mettre (le « + » de Today).
List<Ligne> remplacants(List<Ligne> la, Ligne? x, DateTime d, {required List<Task> taches, required Schedule agenda}) {
  final jour = ymd(d);
  final l = [
    for (final t in taches)
      if (!t.deleted && t.meta['apercuIdees'] != true && t.meta['agenda'] == null && t.seReprend) t
  ]..sort((a, b) => a.prio != b.prio ? a.prio.compareTo(b.prio) : a.rank.compareTo(b.rank));
  // Une ligne sans heure n'a rien à échanger : elle ne peut que laisser sa place.
  bool va(Ligne y) => y.debut == null ? !y.faite : x?.placee != false && etirable(y);
  final revient = <Ligne>[], todo = <Ligne>[];
  for (final t in l) {
    if (t.id == x?.tache?.id) continue;
    final ici = la.where((y) => y.tache?.id == t.id).firstOrNull;
    if (ici == null || va(ici)) (t.seRefait ? revient : todo).add(ici ?? aPlacer(t, d));
  }
  final noms = <String>{if (x?.sorte == Sorte.bloc) x!.nom};
  for (final b in [
    for (final sienne in [true, false])
      for (final b in agenda.blocks)
        if (b.fixed && b.end > b.start && (b.week == '*' || b.week == agenda.weekOf(d)) == sienne) b
  ]) {
    final (nom, detail) = nomEtDetail(b.label);
    // Un rendez-vous ne se met pas à la place d'autre chose ; un bloc qui nomme une tâche, c'est elle.
    if (noms.contains(nom) ||
        _rendezVous(b.label) ||
        l.any((t) => _nommee(b.label, t) != null || (t.repeats && _nommee(b.label, t, large: true) != null))) {
      continue;
    }
    final ici = la.where((y) => (y.sorte == Sorte.bloc || y.sorte == Sorte.date) && y.nom == nom).firstOrNull;
    // Mis un autre jour, il y reste : un bloc du même nom prend le relais.
    final parti = agenda.moves.any((m) => m['key'] == '${b.id}|$jour' && '${m['toDate'] ?? ''}'.isNotEmpty);
    if (ici == null && parti) continue;
    noms.add(nom);
    if (ici != null && !va(ici)) continue;
    revient.add(ici ??
        Ligne(Sorte.bloc, 'b:${b.id}|$jour', nom, null, b.end - b.start,
            detail: detail, bloc: Occ(b, jour, jour, b.start, b.end, true), travail: travailDit(b.label)));
  }
  return [...revient, ...todo];
}
