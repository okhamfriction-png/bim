// Ce qui se garde d'un jour à l'autre. Une tâche qui revient porte le contenu de sa journée :
// les vidéos d'actu, la maxime, la question du micro-trottoir. Au changement de jour, ce
// contenu est rangé à sa date (`meta.passe`), et l'historique le relit tel qu'il était. Les
// vidéos, elles, repartent à blanc chaque matin : c'est Marouane qui les remplit.
//
// `meta.lot`   : le jour (aaaa-mm-jj) auquel appartient ce que la tâche montre ;
// `meta.vides` : combien de vidéos vides l'attendent chaque matin ;
// `meta.passe` : jour → { subs: [les vidéos, leurs textes, leurs cases] } ou { textes: {…} }.
//                Un texte n'est rangé que s'il change : il vaut jusqu'au rangement suivant.
// Mêmes règles au bureau (bureau/src/lib/jours.js) et dans la commande (bin/bim).
import 'dart:convert';

import 'models.dart';
import 'types.dart';

/// Les vidéos vides qui attendent chaque matin.
const videosPerDay = 4;

/// Au-delà, les textes d'une journée s'allègent : il reste ses titres et ses cases. Le fichier
/// partagé doit rester sous 1 Mo, la limite de lecture de GitHub.
const textsKeptDays = 60;

DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

List<Sub> blankVideos(int n) => [for (var i = 1; i <= n; i++) Sub('Vidéo $i')];

bool _empty(Sub s, int i) =>
    s.title == 'Vidéo ${i + 1}' &&
    !s.done &&
    s.note.trim().isEmpty &&
    s.result.isEmpty &&
    s.data.isEmpty &&
    s.parts.values.every((v) => v.trim().isEmpty);

extension Jours on Task {
  /// Son contenu appartient-il à une journée ? Vidéos, micro-trottoir et maxime qui reviennent.
  bool get dated => repeats && hasScript(typeOf(this));

  /// Repart-elle à blanc chaque matin ? Les vidéos du jour, et elles seules.
  bool get blankDaily =>
      dated && typeOf(this) == 'video' && (subs.isNotEmpty || meta['vides'] != null);
  int get blanks => (meta['vides'] as num?)?.toInt() ?? videosPerDay;

  String get lot => '${meta['lot'] ?? ''}';
  Map<String, Map<String, dynamic>> get passe => {
        for (final e in ((meta['passe'] as Map?) ?? const {}).entries)
          if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map)
      };

  Map<String, dynamic> _texts() => {
        for (final k in [
          for (final s in schemeOf(typeOf(this))) s.$1,
          'hook', 'description', 'script', 'camera',
        ])
          if ('${meta[k] ?? ''}'.trim().isNotEmpty) k: meta[k],
      };

  Map<String, dynamic> _textsAt(String day, Map<String, Map<String, dynamic>> from) {
    final keys = [
      for (final e in from.entries)
        if (e.value['textes'] is Map && e.key.compareTo(day) <= 0) e.key
    ]..sort();
    return keys.isEmpty ? {} : Map<String, dynamic>.from(from[keys.last]!['textes'] as Map);
  }

  /// Les sous-tâches telles qu'elles étaient ce jour-là, cases comprises. Un jour où rien n'a
  /// été rempli rend ses vidéos vides ; s'il n'en reste que le compte, autant de cases cochées.
  List<Sub> subsOn(DateTime d) {
    final day = ymd(d);
    if (!repeats || day.compareTo(ymd(DateTime.now())) >= 0) return subs;
    final kept = passe[day]?['subs'];
    if (kept is List) {
      return [for (final x in kept) Sub.fromJson(Map<String, dynamic>.from(x as Map))];
    }
    if (!blankDaily) return const [];
    final n = countOn(d);
    final out = blankVideos(n > blanks ? n : blanks);
    for (final s in out.take(n)) {
      s.done = true;
    }
    return out;
  }

  /// Vrai si la journée a gardé ses vidéos une par une (et pas seulement leur nombre).
  bool keptOn(DateTime d) => passe[ymd(d)]?['subs'] is List;

  /// Range les cases d'un jour passé.
  void keepSubs(DateTime d, List<Sub> l) {
    final p = passe;
    final day = ymd(d);
    p[day] = {...?p[day], 'subs': [for (final s in l) s.toJson()]};
    meta['passe'] = p;
  }

  /// Les textes que la tâche portait ce jour-là : la maxime, la question du micro-trottoir.
  Texts textsOn(DateTime d) {
    final day = ymd(d);
    if (!dated || day.compareTo(ymd(DateTime.now())) >= 0) return Texts.ofTask(this);
    return Texts.from(_textsAt(day, passe), typeOf(this));
  }

  /// Passe au jour `now` : range la journée précédente et, pour les vidéos, en pose des vides.
  /// Rend vrai si quelque chose a bougé. Le résultat ne dépend que de la tâche et du jour :
  /// deux appareils qui partent du même état arrivent au même.
  bool rollTo(DateTime now) {
    final today = ymd(now);
    if (deleted || !dated || lot.compareTo(today) >= 0) return false;
    final midnight = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    // Première fois : la tâche n'a pas de jour. Ce qu'elle montre y est depuis qu'on l'a touchée.
    final first = lot.isEmpty;
    final since = _at(updatedAt);
    final fresh = !since.isBefore(midnight);
    final p = passe;
    if (blankDaily) {
      if (!first || !fresh) {
        var d = first ? DateTime(since.year, since.month, since.day) : dateOf(lot);
        final week = DateTime(now.year, now.month, now.day - 7);
        if (first && d.isBefore(week)) d = week;
        final last = first ? yesterday : d;
        for (; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
          final day = [
            for (final s in subs) Sub.fromJson(s.toJson())..done = subDoneOn(s, d)
          ];
          for (final s in day) {
            if (!s.done) s.doneAt = null;
          }
          if (day.indexed.every((e) => _empty(e.$2, e.$1))) continue;
          p[ymd(d)] = {'subs': [for (final s in day) s.toJson()]};
        }
        subs = blankVideos(blanks);
      }
      meta['vides'] = blanks;
    } else {
      final day = first ? ymd(fresh ? yesterday : since) : lot;
      final mine = _texts();
      if (jsonEncode(mine) != jsonEncode(_textsAt(day, p))) p[day] = {'textes': mine};
    }
    _lighten(p, ymd(DateTime(now.year, now.month, now.day - textsKeptDays)));
    if (p.isNotEmpty) {
      meta['passe'] = {for (final k in p.keys.toList()..sort()) k: p[k]};
    }
    meta['lot'] = today;
    // Déjà touchée aujourd'hui : un cran de plus, pour que ce passage l'emporte à la fusion.
    if (fresh) updatedAt++;
    return true;
  }

  static void _lighten(Map<String, Map<String, dynamic>> p, String before) {
    final old = [for (final k in p.keys) if (k.compareTo(before) < 0) k]..sort();
    final texts = [for (final k in old) if (p[k]!['textes'] is Map) k];
    for (final k in old) {
      if (p[k]!['subs'] is List) {
        p[k] = {
          'subs': [
            for (final s in p[k]!['subs'] as List)
              {'title': (s as Map)['title'], 'done': s['done'] == true}
          ]
        };
      } else if (texts.isNotEmpty && k != texts.last) {
        // Le plus récent des anciens vaut encore pour les jours qui suivent : il reste.
        p.remove(k);
      }
    }
  }
}
