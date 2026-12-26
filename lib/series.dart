// Les séries : depuis combien de temps un objectif est tenu sans en rater un, et le rang que ça donne.
// Les objectifs sont les cinq cases Santé et les tâches qui reviennent certains jours de la semaine.
// Mêmes règles au bureau (bureau/src/lib/series.js), mêmes cas d'essai (mcp/essais/series.json).
import 'dart:math';

import 'package:flutter/material.dart';

import 'models.dart';
import 'sante.dart';
import 'store.dart';
import 'types.dart';

/// Un rang : à partir de combien de jours, son nom, ce que ça fait en clair, et son habit.
class Rang {
  final int jours;
  final String nom, duree, emoji;
  final IconData icon;
  final Color a, b;
  const Rang(this.jours, this.nom, this.duree, this.emoji, this.icon, this.a, this.b);
}

const rangs = [
  Rang(7, 'Bronze', '7 jours', '🥉', Icons.military_tech_rounded, Color(0xFFB4632A), Color(0xFF8A4518)),
  Rang(14, 'Argent', '2 semaines', '🥈', Icons.military_tech_rounded, Color(0xFF718096), Color(0xFF4A5568)),
  Rang(21, 'Or', '3 semaines', '🥇', Icons.military_tech_rounded, Color(0xFFC27C0A), Color(0xFF8F5200)),
  Rang(30, 'Platine', '1 mois', '🏅', Icons.workspace_premium_rounded, Color(0xFF0D9488), Color(0xFF0F5F5A)),
  Rang(60, 'Diamant', '2 mois', '💎', Icons.diamond_rounded, Color(0xFF0284C7), Color(0xFF4338CA)),
  Rang(90, 'Maître', '3 mois', '🛡️', Icons.shield_rounded, Color(0xFF9333EA), Color(0xFF5B21B6)),
  Rang(180, 'Champion', '6 mois', '🏆', Icons.emoji_events_rounded, Color(0xFFE11D48), Color(0xFF881337)),
  Rang(365, 'Légende', '1 an', '👑', Icons.auto_awesome_rounded, Color(0xFFB45309), Color(0xFF111827)),
];

/// La place du rang atteint avec ce nombre de jours ; -1 avant le premier.
int rangIndex(int jours) => rangs.lastIndexWhere((r) => jours >= r.jours);

/// « 9 jours », puis « 2 semaines », « 1 mois » : le palier atteint, comme on le dit.
String dureeSerie(int jours) =>
    jours < 14 ? '$jours jour${jours > 1 ? 's' : ''}' : rangs[rangIndex(jours)].duree;

/// Une série en cours. `attend` : la veille n'est pas encore cochée, il reste la journée pour le faire.
typedef Serie = ({int jours, bool attend, DateTime? debut, DateTime? fin});

DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int _ecart(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// Du premier au dernier jour tenu, sans jour attendu manqué entre les deux. La journée en cours ne
/// casse rien, et la veille se coche encore aujourd'hui : c'est comme ça qu'il remplit la santé.
/// `tenu` rend false pour un jour dit raté, null pour un jour pas rempli.
Serie serieDe(DateTime auj, DateTime depuis,
    {required bool Function(DateTime) attendu, required bool? Function(DateTime) tenu}) {
  DateTime? debut, fin;
  var trou = false;
  for (var d = auj, i = 0; !d.isBefore(depuis); d = _plus(d, -1), i++) {
    final h = tenu(d);
    if (h == true) {
      fin ??= d;
      debut = d;
    } else if (attendu(d)) {
      if (h == false || i > 1) break;
      if (i == 1) trou = true;
    }
  }
  if (debut == null) return (jours: 0, attend: false, debut: null, fin: null);
  final attend = trou && debut.isBefore(_plus(auj, -1));
  // La veille pas encore cochée ne compte pas : elle s'ajoutera en la cochant.
  final n = _ecart(debut, fin!) + 1 - (attend && fin == auj ? 1 : 0);
  return (jours: n, attend: attend, debut: debut, fin: fin);
}

/// La plus longue série de toujours, celle en cours comprise.
int recordDe(DateTime auj, DateTime depuis, int enCours,
    {required bool Function(DateTime) attendu, required bool? Function(DateTime) tenu}) {
  var best = enCours;
  DateTime? debut;
  for (var d = depuis; d.isBefore(_plus(auj, -1)); d = _plus(d, 1)) {
    if (tenu(d) == true) {
      debut ??= d;
      best = max(best, _ecart(debut, d) + 1);
    } else if (attendu(d)) {
      debut = null;
    }
  }
  return best;
}

/// Un objectif et où il en est.
class Objectif {
  final String id, nom, type; // `type` : la case Santé (« p », « m »…) ou le type de la tâche
  final bool sante;
  final IconData icon;
  final Color color;
  final Serie serie;
  final int record;
  const Objectif(this.id, this.nom, this.type, this.sante, this.icon, this.color, this.serie, this.record);

  int get jours => serie.jours;
  int get index => rangIndex(jours);
  Rang? get rang => index < 0 ? null : rangs[index];
  Rang? get prochain => index + 1 < rangs.length ? rangs[index + 1] : null;
}

/// Tous les objectifs, la plus longue série d'abord. Le record relit tout : seulement si on le montre.
List<Objectif> objectifs({bool records = false, DateTime? now}) {
  final n = now ?? DateTime.now();
  final auj = DateTime(n.year, n.month, n.day);
  final out = <Objectif>[];
  void add(String id, String nom, String type, bool sante, IconData icon, Color color, DateTime depuis,
      bool Function(DateTime) attendu, bool? Function(DateTime) tenu) {
    final s = serieDe(auj, depuis, attendu: attendu, tenu: tenu);
    final r = records ? recordDe(auj, depuis, s.jours, attendu: attendu, tenu: tenu) : s.jours;
    out.add(Objectif(id, nom, type, sante, icon, color, s, r));
  }

  final jours = <String, Map>{
    for (final e in store.schedule.events)
      if (e['sante'] is String && e['deleted'] != true) e['sante'] as String: e
  };
  final premier = jours.isEmpty ? auj : dateOf(jours.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b));
  for (final k in santeKeys) {
    add('sante-${k.$1}', k.$2, k.$1, true, k.$4, k.$3, premier, (_) => true,
        (d) => jours[ymd(d)]?[k.$1] as bool?);
  }
  for (final t in store.tasks) {
    if (t.deleted || t.repeat != 'jours' || t.status == 'dropped' || t.parked) continue;
    final faits = t.doneDays.toSet();
    final from = t.repeatFrom;
    final (icon, color) = taskLook(t);
    add(t.id, t.title, typeOf(t), false, icon, color, DateTime(from.year, from.month, from.day),
        (d) => t.dueOn(d, kids: store.kidsOn(d)), (d) => faits.contains(ymd(d)) ? true : null);
  }
  final rang = {for (final (i, o) in out.indexed) o.id: i}; // à égalité, l'ordre de l'écran
  return out..sort((a, b) => a.jours != b.jours ? b.jours - a.jours : rang[a.id]! - rang[b.id]!);
}

/// Jusqu'à quel jour cette série tient à coup sûr : le widget l'efface ensuite de lui-même.
String serieJusqua(Serie s, DateTime auj) {
  if (s.attend) return ymd(auj);
  final a = _plus(s.fin!, 2), b = _plus(auj, 1);
  return ymd(a.isAfter(b) ? a : b);
}
