// Ce qu'il change dans ses agendas Google depuis Bim. Un geste : {id, at, op: ajout | modif | suppr,
// a: agenda, u: événement, o: passage d'une série, q: seul | suite, d: son jour avant, ev: le nouvel
// événement}. Le Mac le fait dans Google (mcp/agent/agendas.py) ; d'ici là, Bim le montre déjà fait.
// Même règle que agendas.py et bureau/src/lib/gestes.js : les trois passent les essais de
// mcp/essais/gestes.json.
import 'models.dart';

typedef Article = Map<String, dynamic>;

String plusDays(String d, int n) {
  final x = dateOf(d);
  return ymd(DateTime(x.year, x.month, x.day + n));
}

int daysBetween(String a, String b) {
  final x = dateOf(a), y = dateOf(b);
  return DateTime.utc(y.year, y.month, y.day).difference(DateTime.utc(x.year, x.month, x.day)).inDays;
}

/// Un événement {t, l, j, d, s, f, e} (du jour d au jour f, compris) : ses articles, un par jour.
List<Article> pieces(Article ev, Article base) {
  final all = ev['j'] == true;
  final s = (ev['s'] as num).toInt();
  var e = (ev['e'] as num).toInt();
  var n = daysBetween('${ev['d']}', '${ev['f']}');
  if (n < 0) n = 0;
  if (!all && n > 0 && e == 0) {
    n--; // finit à minuit : rien le dernier jour
    e = 1440;
  }
  return [
    for (var i = 0; i <= n; i++)
      () {
        final from = all || i > 0 ? 0 : s, to = all || i < n ? 1440 : e;
        return <String, dynamic>{
          ...base,
          'd': plusDays('${ev['d']}', i),
          's': from,
          'e': to,
          't': ev['t'],
          if (from == 0 && to == 1440) 'j': true,
          if (from == 0 && to == 1440 && !all) 'h': true,
          if ('${ev['l'] ?? ''}'.isNotEmpty) 'l': ev['l'],
          if (n > 0) 'w': [ev['d'], all ? 0 : s, plusDays('${ev['d']}', n), all ? 1440 : e],
        };
      }(),
  ];
}

/// Cet article est-il celui que le geste touche ? « suite » : ce passage et tous les suivants.
bool aims(Article x, Article g) {
  if (x['a'] != g['a'] || x['u'] != g['u']) return false;
  return g['q'] == 'suite' && g['o'] != null
      ? '${x['o'] ?? ''}'.compareTo('${g['o']}') >= 0
      : x['o'] == g['o'];
}

/// Les articles tels qu'ils seront une fois le geste fait.
List<Article> applyGesture(List<Article> items, Article g) {
  if (g['op'] == 'ajout') {
    return [...items, ...pieces(g['ev'], {'a': g['a'], 'u': g['u'] ?? 'geste-${g['id']}'})];
  }
  final rest = [for (final x in items) if (!aims(x, g)) x];
  if (g['op'] == 'suppr') return rest;
  final ev = g['ev'] as Map<String, dynamic>;
  final seen = <String, Article>{};
  for (final x in items) {
    if (aims(x, g)) seen.putIfAbsent('${x['o']}', () => x);
  }
  final shift = daysBetween('${g['d']}', '${ev['d']}'); // la série entière bouge d'autant
  final long = daysBetween('${ev['d']}', '${ev['f']}');
  for (final x in seen.values) {
    final start = '${x['w'] is List ? x['w'][0] : x['d']}';
    final d = g['q'] == 'suite' ? plusDays(start, shift) : '${ev['d']}';
    rest.addAll(pieces({...ev, 'd': d, 'f': plusDays(d, long)},
        {for (final k in const ['a', 'u', 'o', 'i', 'v']) if (x.containsKey(k)) k: x[k]}));
  }
  return rest;
}

/// Un article tel qu'on le modifie : son début et sa fin entiers, même à cheval sur deux jours.
Article whole(Article x) {
  final w = x['w'] is List ? x['w'] as List : [x['d'], x['s'], x['d'], x['e']];
  final all = x['j'] == true && x['h'] != true;
  var f = '${w[2]}';
  var e = (w[3] as num).toInt();
  if (all) {
    e = 0;
  } else if (e == 1440) {
    f = plusDays(f, 1);
    e = 0;
  }
  return {
    't': x['t'],
    'l': x['l'] ?? '',
    if (all) 'j': true,
    'd': w[0],
    's': all ? 0 : w[1],
    'f': f,
    'e': e,
  };
}
