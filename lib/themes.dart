// Ce qui se prépare à l'avance : une tâche revient toute seule, mais son thème se choisit pour une
// date. « Lundi 4 janvier, le micro-trottoir sur ce sujet. »
//
// `meta.themes` : jour (aaaa-mm-jj) → [les thèmes de ce jour-là], un seul le plus souvent, plusieurs
//                 pour les vidéos qui se tournent à la file. Le thème d'une tâche à idées est une de
//                 ses idées : écrit ici, il entre dans sa liste ; fait, il est archivé comme les autres.
// Un thème posé un jour où la tâche ne vient pas d'habitude la fait venir ce jour-là ; sans thème, c'est
// `meta.aussi` : [les jours ajoutés], le contraire de `meta.sauf`.
// Mêmes règles au bureau (bureau/src/lib/themes.js) et dans la commande (`bim theme`).
import 'file_idees.dart';
import 'jours.dart';
import 'models.dart';

DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

extension Themes on Task {
  List<String> _poses(String jour) {
    final l = (meta['themes'] as Map?)?[jour];
    return l is List ? [for (final x in l) '$x'] : const [];
  }

  /// Ses thèmes portent-ils sur ses idées ?
  bool get themesIdees => meta['formatIdees'] != null;

  /// Se refait-elle ? Elle revient d'elle-même, ou elle garde ses idées d'une fois sur l'autre (la face cam).
  bool get seRefait => repeats || themesIdees;

  /// Peut-on la mettre dans un jour ? Faite un autre jour, la face cam se reprend tant qu'il lui reste des idées.
  bool get seReprend =>
      repeats ||
      open ||
      (themesIdees && counts && status == 'done' && suggestions.isNotEmpty && !doneDay(DateTime.now()));

  /// Ce qui a été choisi pour ce jour-là. Une idée faite un autre jour n'y est plus ; celle qui est
  /// devenue une vidéo de Publier reste prévue.
  List<String> themesPoses(DateTime d) {
    if (meta['themes'] == null) return const [];
    final jour = ymd(d), l = _poses(jour);
    if (l.isEmpty) return l;
    final faites = {
      for (final i in idees)
        if (i['etat'] == 'faite' && i['video'] == null && i['realiseeLe'] != jour) i['texte']
    };
    return [for (final x in l) if (!faites.contains(x)) x];
  }

  /// Le thème de ce jour-là. YouTube s'écrit, se filme et se monte dans la semaine : le sujet posé
  /// le mardi vaut encore le samedi, tant qu'un autre ne l'a pas remplacé.
  List<String> themesOn(DateTime d) {
    var l = themesPoses(d);
    if (meta['titresJour'] is Map) {
      for (var i = 1; l.isEmpty && i < d.weekday; i++) {
        l = themesPoses(_plus(d, -i));
      }
    }
    return l;
  }

  /// Un sujet suivi sur plusieurs jours, et ce n'est pas encore le dernier : la séance se coche,
  /// l'idée n'est pas finie.
  bool sujetSuivi(DateTime d) =>
      ((meta['finIdeeJour'] as num?) ?? 0) > d.weekday && themesOn(d).isNotEmpty;

  /// L'idée qui porte ce texte, avec son résumé ; sinon le texte tel quel.
  Map<String, dynamic> ideeDe(String x) =>
      idees.where((i) => i['texte'] == x).firstOrNull ?? {'texte': x};

  /// Le thème tel qu'il se lit sous le nom de la tâche.
  String themeDit(DateTime d) => themesOn(d).map((x) => sujet(ideeDe(x))).join(' · ');

  /// Ses idées, celles prévues ce jour-là d'abord.
  List<Map<String, dynamic>> suggestionsLe(DateTime d) {
    final prevus = themesOn(d), l = suggestions;
    return [
      for (final i in l) if (prevus.contains(i['texte'])) i,
      for (final i in l) if (!prevus.contains(i['texte'])) i,
    ];
  }

  /// Ce qu'on peut choisir pour ce jour-là : ce qui est déjà posé, puis ses idées. Une tâche dont les thèmes
  /// s'écrivent à part propose aussi ceux qui sont restés sans coche.
  List<Map<String, dynamic>> themesProposes(DateTime d) {
    final now = DateTime.now(), l = {for (final x in themesPoses(d)) x: ideeDe(x)};
    for (final i in suggestions) {
      l.putIfAbsent(i['texte'], () => i);
    }
    if (!themesIdees) {
      for (var i = 1; i <= textsKeptDays; i++) {
        final passe = _plus(now, -i);
        if (doneDay(passe)) continue;
        for (final x in _poses(ymd(passe))) {
          if (themePrevu(x, sauf: d) == null) l.putIfAbsent(x, () => {'texte': x});
        }
      }
    }
    return l.values.toList();
  }

  /// Prévue ce jour-là avec un thème, ou hors de ses jours, et pas retirée depuis. Retirée, elle garde son thème : il revient
  /// avec elle si elle y est remise, et il peut servir un autre jour d'ici là.
  bool prepareeLe(DateTime d) =>
      !skippedOn(d) && (themesPoses(d).isNotEmpty || ajoutee.contains(ymd(d)));

  /// Le jour à venir où ce thème est déjà prévu, à part `sauf`.
  DateTime? themePrevu(String x, {DateTime? sauf}) {
    final now = ymd(DateTime.now());
    final jours = [
      for (final k in ((meta['themes'] as Map?) ?? const {}).keys)
        if ('$k'.compareTo(now) >= 0 &&
            (sauf == null || k != ymd(sauf)) &&
            !skipped.contains(k) &&
            _poses('$k').contains(x))
          '$k'
    ]..sort();
    return jours.isEmpty ? null : dateOf(jours.first);
  }

  /// Choisit les thèmes d'un jour ; aucun = le jour redevient comme les autres. Une idée ne se fait
  /// qu'une fois : reprise ici, elle quitte l'autre jour où elle était prévue.
  void prevoir(DateTime d, Iterable<String> choix) {
    final now = DateTime.now(), jour = ymd(d);
    final vieux = ymd(_plus(now, -textsKeptDays));
    final m = {
      for (final k in ((meta['themes'] as Map?) ?? const {}).keys)
        if ('$k'.compareTo(vieux) >= 0) '$k': _poses('$k').toList()
    };
    final l = <String>{
      for (final x in choix)
        if (ideePropre(x).isNotEmpty)
          idees.any((i) => i['texte'] == x) ? x : '${ideeDite(x)?['texte'] ?? ideePropre(x)}'
    }.toList();
    if (themesIdees) {
      for (final x in l) {
        ajouterIdee(x);
        for (final e in m.entries) {
          if (e.key != jour && e.key.compareTo(ymd(now)) >= 0) e.value.remove(x);
        }
      }
    }
    m[jour] = l;
    if (l.isNotEmpty && skipped.contains(jour)) meta['sauf'] = skipped.toList()..remove(jour);
    m.removeWhere((_, v) => v.isEmpty);
    if (m.isEmpty) {
      meta.remove('themes');
    } else {
      meta['themes'] = {for (final k in m.keys.toList()..sort()) k: m[k]};
    }
  }
}
