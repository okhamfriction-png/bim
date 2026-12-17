// Les agendas Google : plusieurs comptes, en lecture seule. Il colle une adresse par agenda dans
// les réglages (`agendas.json`, comme la liste de courses) ; le Mac les lit toutes les cinq
// minutes (mcp/agent/agendas.py) et dépose les événements dans `google.json`, que l'appli lit.
// Un navigateur n'a pas le droit de lire ces adresses lui-même, d'où le passage par le Mac.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'store.dart';
import 'ui.dart';

/// Une couleur par compte, dans l'ordre où ils ont été ajoutés.
const agendaColors = [
  Color(0xFF4285F4),
  Color(0xFF0F9D58),
  Color(0xFFAB47BC),
  Color(0xFFE67C73),
  Color(0xFF00ACC1),
  Color(0xFF8D6E63),
];

class Agendas extends ChangeNotifier {
  /// Les adresses : {id, nom, url, updatedAt, deleted?}. Chacune ouvre un agenda : elles ne
  /// vivent que dans le dépôt privé et sur ses appareils.
  List<Map<String, dynamic>> raw = [];

  /// Ce que le Mac a lu. Un événement : {a: agenda, d: jour, s: début, e: fin, t: titre,
  /// j: journée entière, l: lieu, v: lien de la visio}.
  List<Map<String, dynamic>> events = [];
  Map<String, dynamic> states = {}; // par agenda : {ok, nom, erreur}
  String error = '';
  SharedPreferences? _prefs;
  Timer? _debounce;
  bool _syncing = false;

  List<Map<String, dynamic>> get all => [for (final a in raw) if (a['deleted'] != true) a];

  Color colorOf(String id) {
    final i = raw.indexWhere((a) => a['id'] == id);
    return agendaColors[(i < 0 ? 0 : i) % agendaColors.length];
  }

  String nameOf(String id) =>
      '${all.where((a) => a['id'] == id).firstOrNull?['nom'] ?? 'Google'}';

  static String _same(String name, num start) => '${name.trim().toLowerCase()}|${start.toInt()}';

  /// Les événements d'un jour, les journées entières d'abord. Ceux que Bim porte déjà (même nom,
  /// même heure) ne sont pas montrés deux fois.
  List<Map<String, dynamic>> on(DateTime day) {
    final d = ymd(day);
    final ids = {for (final a in all) a['id']};
    final mine = {
      for (final e in store.schedule.eventsOn(day))
        _same('${e['label']}', e['start'] as num)
    };
    return [
      for (final e in events)
        if (e['d'] == d &&
            ids.contains(e['a']) &&
            !mine.contains(_same('${e['t']}', e['s'] as num)))
          e
    ]..sort((a, b) {
        final j = (b['j'] == true ? 1 : 0) - (a['j'] == true ? 1 : 0);
        return j != 0 ? j : (a['s'] as num).compareTo(b['s'] as num);
      });
  }

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(_prefs!.getString('google') ?? '{}') as Map<String, dynamic>;
      _adopt(j['agendas'], j['google']);
    } catch (_) {}
    Timer.periodic(const Duration(seconds: 90), (_) => sync());
    sync();
  }

  static List<Map<String, dynamic>> _maps(dynamic l) =>
      [for (final i in (l as List? ?? [])) Map<String, dynamic>.from(i as Map)];

  void _adopt(dynamic agendas, dynamic google) {
    if (agendas is Map) raw = _maps(agendas['items']);
    if (google is Map) {
      events = _maps(google['items']);
      states = Map<String, dynamic>.from(google['agendas'] as Map? ?? {});
    }
  }

  Map<String, dynamic> get _file =>
      {'v': 1, 'items': [...raw]..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'))};

  void _keep() => _prefs?.setString(
      'google', jsonEncode({'agendas': {'items': raw}, 'google': {'items': events, 'agendas': states}}));

  void _changed() {
    notifyListeners();
    _keep();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1200), sync);
  }

  /// Ajoute un agenda. Rend null si c'est fait, sinon ce qui ne va pas, en clair.
  String? add(String address) {
    final url = address.trim().replaceFirst(RegExp('^webcal://'), 'https://');
    final m = RegExp(r'^https://calendar\.google\.com/calendar/ical/([^/]+)/(private-[0-9a-zA-Z]+|public)/basic\.ics$')
        .firstMatch(url);
    if (m == null) {
      return 'Ce n\'est pas la bonne adresse. Elle commence par '
          'https://calendar.google.com/calendar/ical/ et finit par basic.ics.';
    }
    if (all.any((a) => a['url'] == url)) return 'Cet agenda est déjà là.';
    var name = 'Google';
    try {
      name = Uri.decodeComponent(m.group(1)!);
    } catch (_) {}
    raw.add({'id': newId(), 'nom': name, 'url': url, 'updatedAt': nowMs()});
    _changed();
    return null;
  }

  void rename(Map<String, dynamic> a, String name) {
    if (name.trim().isEmpty || name.trim() == a['nom']) return;
    a['nom'] = name.trim();
    a['updatedAt'] = nowMs();
    _changed();
  }

  /// Retire un agenda : son adresse est effacée tout de suite, ses événements disparaissent.
  void remove(Map<String, dynamic> a) {
    a
      ..['deleted'] = true
      ..['url'] = ''
      ..['updatedAt'] = nowMs();
    _changed();
  }

  /// Où en est un agenda, en clair.
  String stateOf(Map<String, dynamic> a) {
    final s = states[a['id']];
    if (s is! Map) return 'Ses événements arrivent dans quelques minutes';
    if (s['ok'] != true) return '${s['erreur'] ?? 'Agenda illisible pour l\'instant'}';
    final d = ymd(DateTime.now());
    final n = events.where((e) => e['a'] == a['id'] && '${e['d']}'.compareTo(d) >= 0).length;
    return n == 0 ? 'Rien à venir' : '$n à venir';
  }

  bool failed(Map<String, dynamic> a) => states[a['id']] is Map && states[a['id']]['ok'] != true;

  void _merge(Map<String, dynamic> remote) {
    final byId = {for (final a in raw) a['id']: a};
    for (final r in _maps(remote['items'])) {
      final l = byId[r['id']];
      if (l == null) {
        raw.add(r);
      } else if (((r['updatedAt'] ?? 0) as num) > ((l['updatedAt'] ?? 0) as num)) {
        raw[raw.indexOf(l)] = r;
      }
    }
  }

  Future<void> sync() async {
    if (!store.linked || _syncing) return;
    _syncing = true;
    final base = 'https://api.github.com/repos/${store.repo}/contents';
    final headers = {
      'Authorization': 'Bearer ${store.token}',
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    };
    const wait = Duration(seconds: 20);
    Future<(String?, String?)> get(String file) async {
      final r = await http
          .get(Uri.parse('$base/$file?t=${nowMs()}'), headers: headers)
          .timeout(wait);
      if (r.statusCode == 404) return (null, null);
      if (r.statusCode != 200) throw 'GitHub a répondu ${r.statusCode}';
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      return (
        j['sha'] as String,
        utf8.decode(base64.decode((j['content'] as String).replaceAll('\n', '')))
      );
    }

    try {
      for (var n = 0; n < 3; n++) {
        final (sha, theirs) = await get('agendas.json');
        if (theirs != null) _merge(jsonDecode(theirs) as Map<String, dynamic>);
        final mine = const JsonEncoder.withIndent(' ').convert(_file);
        // Écrit seulement si ce qui est dit a changé, pas la façon de l'écrire.
        if (raw.isEmpty || (theirs != null && jsonEncode(jsonDecode(theirs)) == jsonEncode(_file))) {
          break;
        }
        final p = await http
            .put(Uri.parse('$base/agendas.json'),
                headers: headers,
                body: jsonEncode({
                  'message': 'bim : agendas',
                  'content': base64.encode(utf8.encode(mine)),
                  'sha': ?sha,
                }))
            .timeout(wait);
        if (p.statusCode == 200 || p.statusCode == 201) break;
        if (p.statusCode != 409 && p.statusCode != 422) {
          throw 'GitHub a refusé l\'écriture (${p.statusCode})';
        }
      }
      final (_, read) = await get('google.json');
      if (read != null) _adopt(null, jsonDecode(read));
      error = '';
      _keep();
      store.feedWidget(); // le widget montre aussi ces événements
    } catch (e) {
      error = e is TimeoutException ? 'GitHub ne répond pas.' : '$e';
    }
    _syncing = false;
    notifyListeners();
  }
}

final agendas = Agendas();

/// Un événement Google, à un appui : quand, où, quel compte, et de quoi rejoindre la visio.
void openGoogle(BuildContext context, Map<String, dynamic> e) {
  final p = Pal.of(context);
  final c = agendas.colorOf('${e['a']}');
  Widget line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: p.sub),
          const SizedBox(width: 12),
          Expanded(
              child: SelectableText(text, style: TextStyle(fontSize: 15, height: 1.3, color: p.ink))),
        ]),
      );
  final s = (e['s'] as num).toInt(), end = (e['e'] as num).toInt();
  sheet(
      context,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Icon(Icons.event_rounded, color: c, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${e['t']}',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink)),
          ),
        ]),
        line(
            Icons.schedule_rounded,
            '${longDate(dateOf('${e['d']}'))}, '
            '${e['j'] == true ? 'toute la journée' : (end > s ? 'de ${hm(s)} à ${hm(end)}' : 'à ${hm(s)}')}'),
        if ('${e['l'] ?? ''}'.isNotEmpty) line(Icons.place_rounded, '${e['l']}'),
        line(Icons.account_circle_rounded, agendas.nameOf('${e['a']}')),
        if ('${e['v'] ?? ''}'.startsWith('https://')) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
              onPressed: () =>
                  launchUrl(Uri.parse('${e['v']}'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.videocam_rounded),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              label: const Text('Rejoindre la visio', style: TextStyle(fontWeight: FontWeight.w800))),
        ],
      ]));
}

/// Dans les réglages : les agendas suivis, et de quoi en ajouter un.
class GoogleSection extends StatelessWidget {
  const GoogleSection({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: agendas,
      builder: (context, _) {
        final p = Pal.of(context);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tes réunions et tes entretiens apparaissent tout seuls dans ton agenda. Bim les lit, '
              'sans jamais rien changer dans Google.',
              style: TextStyle(color: p.sub)),
          const SizedBox(height: 6),
          for (final a in agendas.all)
            Row(children: [
              Icon(Icons.event_rounded, size: 22, color: agendas.colorOf('${a['id']}')),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => _rename(context, a),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${a['nom']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                      Text(agendas.stateOf(a),
                          style: TextStyle(
                              fontSize: 12.5, color: agendas.failed(a) ? prioColors[0] : p.sub)),
                    ]),
                  ),
                ),
              ),
              IconButton(
                  tooltip: 'Retirer cet agenda',
                  onPressed: () => _remove(context, a),
                  icon: Icon(Icons.close_rounded, size: 21, color: p.sub)),
            ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: () => sheet(context, const AddAgendaSheet()),
              icon: const Icon(Icons.add_rounded),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              label: const Text('Ajouter un agenda Google',
                  style: TextStyle(fontWeight: FontWeight.w800))),
        ]);
      });

  /// Son adresse s'en va avec lui : on demande avant, il faudrait retourner la chercher.
  Future<void> _remove(BuildContext context, Map<String, dynamic> a) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Retirer « ${a['nom']} » ?'),
        content: const Text('Ses événements quittent Bim. Rien ne change dans Google.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Garder')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (yes == true) agendas.remove(a);
  }

  Future<void> _rename(BuildContext context, Map<String, dynamic> a) async {
    final text = TextEditingController(text: '${a['nom']}');
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nom de cet agenda'),
        content: TextField(
            controller: text, autofocus: true, onSubmitted: (v) => Navigator.pop(c, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, text.text), child: const Text('OK')),
        ],
      ),
    );
    if (name != null) agendas.rename(a, name);
  }
}

/// Coller l'adresse d'un agenda, avec le chemin pour la trouver.
class AddAgendaSheet extends StatefulWidget {
  const AddAgendaSheet({super.key});
  @override
  State<AddAgendaSheet> createState() => _AddAgendaSheetState();
}

class _AddAgendaSheetState extends State<AddAgendaSheet> {
  final text = TextEditingController();
  String wrong = '';

  static const steps = [
    'Sur un ordinateur, ouvre Google Agenda avec le compte voulu, puis Paramètres.',
    'À gauche, clique sur le nom de l\'agenda.',
    'Tout en bas, copie « Adresse secrète au format iCal » et colle-la ici.',
  ];

  void add() {
    final no = agendas.add(text.text);
    if (no == null) {
      Navigator.pop(context);
    } else {
      setState(() => wrong = no);
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const Text('Ajouter un agenda Google',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      for (final (i, s) in steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 22,
                child: Text('${i + 1}.',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: p.sub))),
            Expanded(child: Text(s, style: TextStyle(fontSize: 14.5, height: 1.35, color: p.ink))),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://calendar.google.com/calendar/r/settings'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Ouvrir les paramètres de Google Agenda')),
      ),
      const SizedBox(height: 8),
      TextField(
          controller: text,
          autocorrect: false,
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() => wrong = ''),
          onSubmitted: (_) => add(),
          decoration: InputDecoration(
              labelText: 'Adresse secrète au format iCal',
              errorText: wrong.isEmpty ? null : wrong,
              errorMaxLines: 3)),
      const SizedBox(height: 8),
      Text('Un autre compte ? Recommence avec lui : tu peux en ajouter autant que tu veux. Cette '
          'adresse ouvre ton agenda, elle reste dans tes données privées.',
          style: TextStyle(fontSize: 12.5, height: 1.35, color: p.sub)),
      const SizedBox(height: 16),
      FilledButton(
          onPressed: text.text.trim().isEmpty ? null : add,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          child: const Text('Ajouter', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
    ]);
  }
}
