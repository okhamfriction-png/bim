// Les statistiques : ce qui a été fait, semaine par semaine ou mois par mois, et ce qui ne l'a pas
// été. Tout est recalculé à partir des tâches, rien n'est enregistré ici. La page elle-même est
// dans kpi.dart ; le bureau fait les mêmes calculs (bureau/src/lib/stats.js).
import 'package:flutter/material.dart';

import 'icones.dart';
import 'models.dart';
import 'sante.dart' show santeKeys;
import 'store.dart';
import 'types.dart';
import 'ui.dart' show monthNames;

/// Un genre de tâche, tel qu'il se lit dans les camemberts : sa couleur ne change jamais, quels
/// que soient les filtres. L'ordre compte aussi : deux voisins se distinguent toujours.
class Family {
  final String name;
  final IconData icon;
  final Color color;
  const Family(this.name, this.icon, this.color);
}

final families = <String, Family>{
  'video': Family('Vidéos', lookIcon('video'), const Color(0xFFF03A2E)),
  'micro': Family('Micro-trottoir', lookIcon('micro'), const Color(0xFF0891B2)),
  'maxime': Family('Maximes', lookIcon('maxime'), const Color(0xFFD28E05)),
  'destiny': Family('Destiny', lookIcon('theatre'), const Color(0xFF8B5CF6)),
  'montage': Family('Montage', lookIcon('montage'), const Color(0xFF16A34A)),
  'drague': Family('Drague de rue', lookIcon('drague'), const Color(0xFFEC4899)),
  'mission': Family('Mission', lookIcon('mission'), const Color(0xFF3B82F6)),
  'reste': const Family('Le reste', Icons.checklist_rounded, Color(0xFF64748B)),
};

/// Le genre d'une tâche : ce que dit son icône, puis sa catégorie.
String familyOf(Task t) {
  final k = lookOf(t);
  if (const {'micro', 'maxime', 'drague', 'montage'}.contains(k)) return k;
  if (const {'youtube', 'short', 'story', 'face', 'actu', 'video', 'vlog', 'tournage', 'rue'}.contains(k)) {
    return 'video';
  }
  if (t.cat == 'Destiny' || const {'repet', 'promo'}.contains(k)) return 'destiny';
  if (t.cat == 'Mission') return 'mission';
  if (k == 'theatre') return t.cat == 'Contenu' ? 'video' : 'destiny'; // l'impro de rue se filme
  if (k == 'defi' && t.cat == 'Contenu') return 'video';
  if (const {'mission', 'code'}.contains(k)) return 'mission';
  if (t.cat == 'Contenu') {
    if (const {'tri', 'verif', 'ecoute', 'publication'}.contains(k)) return 'montage';
    if (k == 'ecriture') return 'video';
  }
  return 'reste';
}

int _between(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Une semaine, du lundi au dimanche, ou un mois du calendrier. `cut` : ses premiers jours
/// seulement, pour la comparer à une période qui n'est pas finie.
class Span {
  final DateTime from;
  final bool month;
  final int? cut;
  const Span.week(this.from, {this.cut}) : month = false;
  const Span.month(this.from, {this.cut}) : month = true;

  DateTime get _end => month ? DateTime(from.year, from.month + 1) : DateTime(from.year, from.month, from.day + 7);

  /// Le premier jour d'après.
  DateTime get to {
    final n = cut;
    if (n == null) return _end;
    final z = DateTime(from.year, from.month, from.day + n);
    return z.isBefore(_end) ? z : _end;
  }

  bool get running => _end.isAfter(DateTime.now());
  int get days => _between(from, to);
  Span first(int n) => month ? Span.month(from, cut: n) : Span.week(from, cut: n);

  /// « 21 – 27 décembre », « 28 déc. – 3 janv. », « Décembre 2026 ».
  String get label {
    if (month) return '${_cap(monthNames[from.month - 1])} ${from.year}';
    final z = DateTime(from.year, from.month, from.day + 6);
    return from.month == z.month
        ? '${from.day} – ${z.day} ${monthNames[z.month - 1]}'
        : '${from.day} ${shortMonth(from)} – ${z.day} ${shortMonth(z)}';
  }

  @override
  bool operator ==(Object other) =>
      other is Span && other.month == month && other.from == from && other.cut == cut;
  @override
  int get hashCode => Object.hash(from, month, cut);
}

String _cap(String s) => s[0].toUpperCase() + s.substring(1);
const _shorts = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];
String shortMonth(DateTime d) => _shorts[d.month - 1];

/// Une tâche qui revient, sur la période : chaque jour où elle était attendue, et ce qu'il en a
/// été (`full` faite, `part` en partie, `missed` restée sans coche).
class Ritual {
  final Task task;
  final Map<String, String> days = {}; // aaaa-mm-jj → full | part | missed
  Ritual(this.task);
  int get due => days.length;
  int get held => days.values.where((s) => s != 'missed').length;
  double get rate => due == 0 ? 0 : held / due;
}

/// Ce qui a été fait et ce qui ne l'a pas été, sur une période.
class Tally {
  int full = 0, part = 0, missed = 0;
  final Map<String, int> byCat = {}; // catégorie → tâches faites
  final List<Ritual> rituals = [];
  final List<Done> once = []; // faites, et qui ne reviennent pas
  int get done => full + part;
  int get all => done + missed;
}

/// La santé d'une période : pour chaque case, le niveau de chaque jour. Null : un jour qui ne
/// compte pas encore, ou pas du tout. Un jour est tenu dès la première coche, comme pour les séries.
class Health {
  final Map<String, List<int?>> days;
  Health(this.days);
  int held(String k) => days[k]!.where((x) => (x ?? 0) > 0).length;

  /// Combien de jours comptent.
  int get due => days.values.first.where((x) => x != null).length;
}

/// Le calcul, fait une fois pour toute la page. `sort` : '' toutes les semaines, 'sans' ou 'avec'
/// les enfants. `family` : un seul genre de tâche, '' pour tous.
class Stats {
  final DateTime now;
  final List<(DateTime, String, int)> _gains = []; // (jour, genre, points)
  final List<(DateTime, String, Done)> _lines = [];
  final Map<DateTime, bool> _kids = {};
  DateTime? first; // le jour de la toute première chose comptée

  Stats([DateTime? at]) : now = at ?? DateTime.now() {
    final kind = <Task, String>{};
    for (final t in store.tasks) {
      if (t.deleted) continue;
      final k = kind[t] = familyOf(t);
      final c = store.unitPoints(t);
      if (c == 0) continue;
      for (final (at, units) in store.deliveries(t)) {
        final x = DateTime.fromMillisecondsSinceEpoch(at);
        final d = DateTime(x.year, x.month, x.day);
        _gains.add((d, k, units * c));
        if (first == null || d.isBefore(first!)) first = d;
      }
    }
    // Installer une appli ne compte pas : ni point, ni tâche faite.
    for (final e in store.history()) {
      if (lookOf(e.task) != 'installation') _lines.add((dateOf(e.day), kind[e.task]!, e));
    }
  }

  bool kidsOn(DateTime d) => _kids[Schedule.mondayOf(d)] ??= store.kidsOn(d);
  bool _in(DateTime d, Span s, String sort) =>
      !d.isBefore(s.from) && d.isBefore(s.to) && (sort.isEmpty || kidsOn(d) == (sort == 'avec'));

  DateTime get thisWeek => Schedule.mondayOf(now);

  /// Il y a combien de semaines : 0 celle en cours, 1 la dernière.
  int ago(Span s) => _between(s.from, thisWeek) ~/ 7;

  /// Les semaines, de la première où quelque chose a compté à celle en cours.
  List<Span> weeks([String sort = '']) {
    final z = thisWeek;
    var d = first == null ? z : Schedule.mondayOf(first!);
    if (d.isAfter(z)) d = z;
    return [
      for (; !d.isAfter(z); d = DateTime(d.year, d.month, d.day + 7))
        if (sort.isEmpty || kidsOn(d) == (sort == 'avec')) Span.week(d)
    ];
  }

  /// Les mois, du premier où quelque chose a compté au mois en cours.
  List<Span> months() {
    final a = first ?? now;
    return [
      for (var d = DateTime(a.year, a.month);
          !d.isAfter(DateTime(now.year, now.month));
          d = DateTime(d.year, d.month + 1))
        Span.month(d)
    ];
  }

  /// La période à montrer : celle qui contient le lundi `at`, la semaine en cours d'office. Un
  /// mois est celui du jeudi de cette semaine-là. Null : aucune semaine de cette sorte.
  Span? pick({bool month = false, String sort = '', DateTime? at}) {
    final l = month ? months() : weeks(sort);
    if (l.isEmpty) return null;
    final m = at ?? thisWeek;
    final d = month ? DateTime(m.year, m.month, m.day + 3) : m;
    return l.lastWhere((s) => !s.from.isAfter(d), orElse: () => l.first);
  }

  /// Le lundi qui ramène à cette période : la semaine elle-même, la dernière d'un mois.
  static DateTime anchor(Span s) =>
      s.month ? Schedule.mondayOf(DateTime(s.to.year, s.to.month, s.to.day - 4)) : s.from;

  /// À quoi la comparer : la période juste avant, et la dernière semaine de la même sorte. Une
  /// semaine avec les enfants ne se compare vraiment qu'à une autre semaine avec les enfants.
  ({Span? before, Span? same}) refs(Span s, [String sort = '']) {
    final l = s.month ? months() : weeks();
    final i = l.indexOf(s);
    if (i <= 0) return (before: null, same: null);
    final before = l[i - 1];
    if (s.month) return (before: before, same: null);
    final kids = kidsOn(s.from);
    final same = l.take(i).where((w) => kidsOn(w.from) == kids).lastOrNull;
    return (before: sort.isEmpty && before != same ? before : null, same: same);
  }

  /// Celle qu'on met en face : la période de `at`, ou à défaut la voisine. Null : il n'y en a qu'une.
  Span? rival(Span s, {String sort = '', DateTime? at}) {
    final l = s.month ? months() : weeks(sort);
    if (l.length < 2) return null;
    final b = at == null ? null : pick(month: s.month, sort: sort, at: at);
    if (b != null && b != s) return b;
    final i = l.indexOf(s);
    return i > 0 ? l[i - 1] : l[i + 1];
  }

  /// Deux périodes à égalité : tant que l'une est en cours, l'autre s'arrête au même jour. `days` :
  /// le nombre de jours comparés, null si les deux comptent en entier.
  ({Span a, Span b, int? days}) fair(Span a, Span b) {
    if (!a.running && !b.running) return (a: a, b: b, days: null);
    final n = _between(a.running ? a.from : b.from, now) + 1;
    if (n >= a.days && n >= b.days) return (a: a, b: b, days: null);
    return (a: a.first(n), b: b.first(n), days: n);
  }

  /// La santé, case par case. Aujourd'hui ne compte qu'une fois rempli : il se coche le lendemain.
  /// `upTo` : combien de jours regarder, pour en comparer deux.
  Health health(Span s, {String sort = '', int? upTo}) {
    final from = _health;
    final n = upTo ?? healthDays(s);
    bool counts(int i) {
      final d = DateTime(s.from.year, s.from.month, s.from.day + i);
      return i < n && from != null && !d.isBefore(from) && (sort.isEmpty || kidsOn(d) == (sort == 'avec'));
    }

    return Health({
      for (final k in santeKeys)
        k.$1: [
          for (var i = 0; i < s.days; i++)
            counts(i) ? store.healthLevel(ymd(DateTime(s.from.year, s.from.month, s.from.day + i)), k.$1) : null
        ]
    });
  }

  /// Combien de jours de cette période ont une santé à montrer.
  int healthDays(Span s) {
    final n = _between(s.from, now);
    if (n >= s.days) return s.days;
    return n + (santeKeys.any((k) => store.healthLevel(ymd(now), k.$1) > 0) ? 1 : 0);
  }

  /// Le premier jour où la santé a été remplie.
  late final DateTime? _health = () {
    final l = [
      for (final e in store.schedule.events)
        if (e['sante'] is String && e['deleted'] != true) e['sante'] as String
    ]..sort();
    return l.isEmpty ? null : dateOf(l.first);
  }();

  /// Les points de la période, par genre de tâche, dans l'ordre des genres.
  Map<String, int> byFamily(Span s, [String sort = '']) {
    final n = <String, int>{};
    for (final (d, k, v) in _gains) {
      if (_in(d, s, sort)) n[k] = (n[k] ?? 0) + v;
    }
    return {for (final k in families.keys) if (n[k] != null) k: n[k]!};
  }

  int points(Span s, {String sort = '', String family = ''}) {
    final m = byFamily(s, sort);
    return family.isEmpty ? m.values.fold(0, (a, b) => a + b) : m[family] ?? 0;
  }

  /// Jour par jour : les points de chacun, par genre.
  List<Map<String, int>> byDay(Span s, {String sort = '', String family = ''}) {
    final out = [for (var i = 0; i < s.days; i++) <String, int>{}];
    for (final (d, k, v) in _gains) {
      if (!_in(d, s, sort) || (family.isNotEmpty && k != family)) continue;
      final i = _between(s.from, d);
      out[i][k] = (out[i][k] ?? 0) + v;
    }
    return [
      for (final m in out) {for (final k in families.keys) if (m[k] != null) k: m[k]!}
    ];
  }

  /// Un mois se partage entre ses semaines sans et avec les enfants : (sans, avec).
  (int, int) bySort(Span s, {String family = ''}) =>
      (points(s, sort: 'sans', family: family), points(s, sort: 'avec', family: family));

  /// Fait ou pas fait : une ligne d'historique, une tâche un jour donné.
  Tally tally(Span s, {String sort = '', String family = ''}) {
    final out = Tally();
    final rit = <Task, Ritual>{};
    for (final (d, k, e) in _lines) {
      if (!_in(d, s, sort) || (family.isNotEmpty && k != family)) continue;
      final state = !e.kept ? 'missed' : (e.part ? 'part' : 'full');
      switch (state) {
        case 'full':
          out.full++;
        case 'part':
          out.part++;
        default:
          out.missed++;
      }
      if (e.kept) out.byCat[e.task.cat] = (out.byCat[e.task.cat] ?? 0) + 1;
      if (e.task.repeats) {
        (rit[e.task] ??= Ritual(e.task)).days[e.day] = state;
      } else {
        out.once.add(e);
      }
    }
    out.rituals
      ..addAll(rit.values)
      ..sort((a, b) {
        final r = b.rate.compareTo(a.rate);
        if (r != 0) return r;
        return b.due != a.due ? b.due.compareTo(a.due) : a.task.title.compareTo(b.task.title);
      });
    return out;
  }

  /// La moyenne et le record des semaines finies d'une sorte ; null s'il n'y en a pas encore.
  ({int avg, int best})? level(String sort, {String family = ''}) {
    final l = [for (final w in weeks(sort)) if (!w.running) points(w, family: family)];
    if (l.isEmpty) return null;
    return (
      avg: (l.fold(0, (a, b) => a + b) / l.length).round(),
      best: l.reduce((a, b) => a > b ? a : b),
    );
  }
}
