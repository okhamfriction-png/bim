// Les agendas Google : plusieurs comptes, dans les deux sens. Il colle une adresse par agenda dans
// les réglages (`agendas.json`, comme la liste de courses) ; le Mac les lit chaque minute
// (mcp/agent/agendas.py) et dépose les événements dans `google.json`, que l'appli lit. Ce qu'il
// change ici part dans `gestes.json` : le Mac le fait dans Google, puis répond dans `google.json`.
// Un navigateur n'a pas le droit de lire ces adresses lui-même, d'où le passage par le Mac.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'gestes.dart';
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
  /// j: journée entière, l: lieu, v: lien de la visio, u: son identifiant, o: quel passage d'une
  /// série, i: des invités (1) ou un autre organisateur (2), w: son début et sa fin entiers}.
  List<Map<String, dynamic>> _read = [];
  Map<String, dynamic> states = {}; // par agenda : {ok, nom, erreur, ecrit}
  Map<String, dynamic> answers = {}; // par geste, ce que le Mac a répondu : {ok, erreur, t, op, le}

  /// Ce qu'il a changé ici et que le Mac n'a pas encore confirmé.
  List<Map<String, dynamic>> pending = [];
  Set<String> _hushed = {}; // les refus déjà lus
  String lastAgenda = ''; // l'agenda du dernier événement ajouté

  /// Les événements, ses derniers changements déjà faits.
  List<Map<String, dynamic>> get events =>
      _shown ??= pending.fold<List<Map<String, dynamic>>>(_read, applyGesture);
  @visibleForTesting
  set events(List<Map<String, dynamic>> l) {
    _read = l;
    _shown = null;
  }

  List<Map<String, dynamic>>? _shown;
  String error = '';
  SharedPreferences? _prefs;
  Timer? _debounce, _soon;
  bool _syncing = false;

  List<Map<String, dynamic>> get all => [for (final a in raw) if (a['deleted'] != true) a];

  Color colorOf(String id) {
    final i = raw.indexWhere((a) => a['id'] == id);
    return agendaColors[(i < 0 ? 0 : i) % agendaColors.length];
  }

  String nameOf(String id) =>
      '${all.where((a) => a['id'] == id).firstOrNull?['nom'] ?? 'Google'}';

  /// Le Mac a-t-il le droit d'écrire dans cet agenda ?
  bool writes(String id) => states[id] is Map && states[id]['ecrit'] == true;
  List<Map<String, dynamic>> get writable => [for (final a in all) if (writes('${a['id']}')) a];

  /// Peut-on le modifier d'ici ? Son agenda s'écrit, rien n'attend déjà, et personne d'autre ne l'organise.
  bool edits(Map<String, dynamic> e) =>
      writes('${e['a']}') && '${e['u'] ?? ''}'.isNotEmpty && !waits(e) && e['i'] != 2;

  /// Cet événement attend-il le Mac ?
  bool waits(Map<String, dynamic> e) =>
      pending.any((g) => e['u'] == 'geste-${g['id']}' || (e['u'] == g['u'] && e['a'] == g['a']));

  /// Les changements que Google a refusés ces deux derniers jours, tant qu'il ne les a pas lus.
  List<(String, Map<String, dynamic>)> get refusals => [
        for (final e in answers.entries)
          if (e.value is Map &&
              e.value['ok'] != true &&
              !_hushed.contains(e.key) &&
              nowMs() - ((e.value['le'] ?? 0) as num) < 2 * 86400000)
            (e.key, Map<String, dynamic>.from(e.value as Map))
      ];
  void hush(String id) {
    _hushed.add(id);
    _prefs?.setStringList('gestesVus', _hushed.toList());
    notifyListeners();
  }

  void _gesture(Map<String, dynamic> g) {
    pending.add({'id': newId(), 'at': nowMs(), ...g});
    _shown = null;
    _changed();
    store.feedWidget();
  }

  /// Un événement dans Google : `ev` = {t, l, j, d, s, f, e}.
  void create(String agenda, Map<String, dynamic> ev) {
    lastAgenda = agenda;
    _prefs?.setString('agendaDernier', agenda);
    _gesture({'op': 'ajout', 'a': agenda, 'ev': ev});
  }

  Map<String, dynamic> _on(Map<String, dynamic> e, bool rest) => {
        'a': e['a'],
        'u': e['u'],
        if (e['o'] != null) ...{'o': e['o'], 'q': rest ? 'suite' : 'seul'},
        'd': whole(e)['d'],
      };

  /// `rest` : dans une série, ce passage et tous les suivants.
  void edit(Map<String, dynamic> e, Map<String, dynamic> ev, {bool rest = false}) =>
      _gesture({'op': 'modif', ..._on(e, rest), 'ev': ev});
  void delete(Map<String, dynamic> e, {bool rest = false}) =>
      _gesture({'op': 'suppr', ..._on(e, rest), 't': e['t']});

  static String _same(String name, num start) => '${name.trim().toLowerCase()}|${start.toInt()}';

  /// Les événements d'un jour, les journées entières d'abord. Ceux que Bim porte déjà (même nom,
  /// même heure) ne sont pas montrés deux fois, même s'il les a mis ailleurs depuis : ils y sont partis.
  List<Map<String, dynamic>> on(DateTime day) {
    final d = ymd(day);
    final ids = {for (final a in all) a['id']};
    final mine = {
      for (final e in store.schedule.datesOn(day)) ...{
        _same('${e['label']}', e['start'] as num),
        _same('${e['label']}', (e['start0'] ?? e['start']) as num),
      }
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

  Future<void> _ouvrir() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final j = jsonDecode(_prefs!.getString('google') ?? '{}') as Map<String, dynamic>;
      _adopt(j['agendas'], j['google']);
      pending = _maps(j['gestes']);
    } catch (_) {}
  }

  /// Appli fermée : les événements du moment, sans rien écrire (`Store.relire`).
  Future<void> relire() async {
    await _ouvrir();
    if (!store.linked) return;
    final (_, read) = await _get('google.json');
    if (read != null) _adopt(null, jsonDecode(read));
  }

  Future<void> load() async {
    await _ouvrir();
    _hushed = (_prefs!.getStringList('gestesVus') ?? []).toSet();
    lastAgenda = _prefs!.getString('agendaDernier') ?? '';
    Timer.periodic(const Duration(seconds: 90), (_) => sync());
    sync();
  }

  static List<Map<String, dynamic>> _maps(dynamic l) =>
      [for (final i in (l as List? ?? [])) Map<String, dynamic>.from(i as Map)];

  void _adopt(dynamic agendas, dynamic google) {
    if (agendas is Map) raw = _maps(agendas['items']);
    if (google is Map) {
      _read = _maps(google['items']);
      states = Map<String, dynamic>.from(google['agendas'] as Map? ?? {});
      answers = Map<String, dynamic>.from(google['gestes'] as Map? ?? {});
      pending.removeWhere((g) => answers.containsKey(g['id']));
    }
    _shown = null;
  }

  Map<String, dynamic> get _file =>
      {'v': 1, 'items': [...raw]..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'))};

  void _keep() => _prefs?.setString(
      'google',
      jsonEncode({
        'agendas': {'items': raw},
        'google': {'items': _read, 'agendas': states, 'gestes': answers},
        'gestes': pending,
      }));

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
    if (s is! Map) return 'Ses événements arrivent dans une minute';
    if (s['ok'] != true) return '${s['erreur'] ?? 'Agenda illisible pour l\'instant'}';
    final d = ymd(DateTime.now());
    final n = events.where((e) => e['a'] == a['id'] && '${e['d']}'.compareTo(d) >= 0).length;
    return '${n == 0 ? 'Rien à venir' : '$n à venir'}${s['ecrit'] == true ? '' : ' · lecture seule'}';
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

  static const _wait = Duration(seconds: 20);
  String get _base => 'https://api.github.com/repos/${store.repo}/contents';
  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${store.token}',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  Future<(String?, String?)> _get(String file) async {
    final r =
        await http.get(Uri.parse('$_base/$file?t=${nowMs()}'), headers: _headers).timeout(_wait);
    if (r.statusCode == 404) return (null, null);
    if (r.statusCode != 200) throw 'GitHub a répondu ${r.statusCode}';
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return (
      j['sha'] as String,
      utf8.decode(base64.decode((j['content'] as String).replaceAll('\n', '')))
    );
  }

  Future<void> sync() async {
    if (!store.linked || _syncing) return;
    _syncing = true;
    /// Lit un fichier, le fait changer, le réécrit ; recommence si un autre appareil est passé avant.
    Future<void> change(
        String file, String message, Map<String, dynamic>? Function(Map<String, dynamic>?) to) async {
      for (var n = 0; n < 3; n++) {
        final (sha, theirs) = await _get(file);
        final was = theirs == null ? null : jsonDecode(theirs) as Map<String, dynamic>;
        final now = to(was);
        // Écrit seulement si ce qui est dit a changé, pas la façon de l'écrire.
        if (now == null || (was != null && jsonEncode(was) == jsonEncode(now))) return;
        final p = await http
            .put(Uri.parse('$_base/$file'),
                headers: _headers,
                body: jsonEncode({
                  'message': message,
                  'content': base64.encode(utf8.encode(const JsonEncoder.withIndent(' ').convert(now))),
                  'sha': ?sha,
                }))
            .timeout(_wait);
        if (p.statusCode == 200 || p.statusCode == 201) return;
        if (p.statusCode != 409 && p.statusCode != 422) {
          throw 'GitHub a refusé l\'écriture (${p.statusCode})';
        }
      }
      throw 'GitHub est occupé, nouvel essai bientôt';
    }

    try {
      await change('agendas.json', 'bim : agendas', (was) {
        if (was != null) _merge(was);
        return raw.isEmpty ? null : _file;
      });
      final (_, read) = await _get('google.json');
      if (read != null) _adopt(null, jsonDecode(read));
      if (pending.isNotEmpty) {
        await change('gestes.json', 'bim : agenda', (was) {
          final theirs = _maps(was?['items']);
          final known = {for (final g in theirs) g['id']};
          final old = nowMs() - 8 * 86400000;
          return {
            'v': 1,
            'items': [
              for (final g in theirs)
                if (!answers.containsKey(g['id']) && ((g['at'] ?? 0) as num) > old) g,
              for (final g in pending) if (!known.contains(g['id'])) g,
            ]
          };
        });
      }
      error = '';
      _keep();
      store.feedWidget(); // le widget montre aussi ces événements
    } catch (e) {
      error = e is TimeoutException ? 'GitHub ne répond pas.' : '$e';
    }
    _syncing = false;
    // Le Mac répond dans la minute : on guette sa réponse de plus près.
    _soon?.cancel();
    if (pending.isNotEmpty) _soon = Timer(const Duration(seconds: 12), sync);
    notifyListeners();
  }
}

final agendas = Agendas();

/// Dans les réglages : les agendas suivis, et de quoi en ajouter un.
class GoogleSection extends StatelessWidget {
  const GoogleSection({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: agendas,
      builder: (context, _) {
        final p = Pal.of(context);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tes réunions et tes entretiens apparaissent tout seuls dans ton agenda. Ce que tu '
              'ajoutes, modifies ou supprimes ici part aussi dans Google.',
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
