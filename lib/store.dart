import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show EditableText, FocusManager;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'alertes.dart';
import 'file_idees.dart';
import 'google.dart';
import 'heures.dart';
import 'icones.dart';
import 'jours.dart';
import 'models.dart';
import 'series.dart';
import 'themes.dart';
import 'types.dart';
import 'ui.dart' show hm;
import 'widget.dart';

final store = Store();

/// État de l'appli : tâches, blocs fixes, sauvegarde locale et synchro GitHub.
/// Colonnes de la santé du jour : clé enregistrée → libellé.
/// Les paniers d'une case santé tenue au mieux.
const healthMax = 2;

const healthNames = {
  'p': 'Santé physique',
  'm': 'Santé mentale',
  'r': 'Réveil',
  'l': 'Lecture',
  't': 'Téléphone',
};

/// Une ligne mise à une heure : celle qu'elle a prise, les lignes poussées et la leur, et de quoi tout remettre.
typedef Mise = ({int heure, List<(String, int)> suite, VoidCallback undo});

class Store extends ChangeNotifier {
  List<Task> tasks = [];
  Schedule schedule = Schedule();

  String repo = '';
  String token = '';
  String themeMode = 'system'; // apparence : system | light | dark | auto (selon l'heure)
  int darkFrom = 19; // en mode horaire : heure où l'appli passe en sombre
  int lightFrom = 7; // en mode horaire : heure où elle repasse en clair

  /// Vrai si le mode horaire demande le thème sombre à cette heure-ci.
  bool get darkNow {
    final h = DateTime.now().hour;
    if (darkFrom == lightFrom) return false;
    return darkFrom > lightFrom ? (h >= darkFrom || h < lightFrom) : (h >= darkFrom && h < lightFrom);
  }

  void toggleSection(String k) {
    openSections.contains(k) ? openSections.remove(k) : openSections.add(k);
    _prefs.setStringList('sections2', openSections.toList());
    notifyListeners();
  }

  /// Les priorités cochées dans le filtre du To do : P0 seule au départ, puis ce qu'il a coché,
  /// gardé d'une ouverture à l'autre.
  Set<int> shownPrios = {0};

  void togglePrio(int p) {
    shownPrios.contains(p) ? shownPrios.remove(p) : shownPrios.add(p);
    _keepPrios();
  }

  /// « Tout » et « Aucun », en haut du filtre.
  void showAllPrios(bool all) {
    shownPrios = all ? {0, 1, 2, 3} : {};
    _keepPrios();
  }

  void _keepPrios() {
    _prefs.setStringList('todoPrios', [for (final x in shownPrios) '$x']);
    notifyListeners();
  }

  void setPrio(Task t, int p) {
    if (t.priority == p) return;
    t.priority = p;
    touch(t);
  }

  void setThemeHours({int? dark, int? light}) {
    if (dark != null) darkFrom = dark % 24;
    if (light != null) lightFrom = light % 24;
    _prefs.setInt('darkFrom', darkFrom);
    _prefs.setInt('lightFrom', lightFrom);
    notifyListeners();
  }
  int widgetOpacity = 100; // opacité du fond du widget Android, en %
  Set<int> widgetPrios = {0}; // priorités du To do montrées dans le widget : P0, comme dans l'appli
  /// Sections dépliées dans « À faire dans le sprint » : doing | todo | done.
  Set<String> openSections = {'doing'};
  String agendaView = 'mois'; // vue de l'agenda à l'ouverture : jour | semaine | mois | annee
  String syncState = 'off'; // off | sync | ok | error
  String syncError = '';
  int? lastSync;

  late SharedPreferences _prefs;
  Timer? _debounce;
  bool _syncing = false;

  Future<void> load() async {
    await _ouvrir();
    _purge();
    _newDay();
    await loadWidgetConfig();
    Timer.periodic(const Duration(seconds: 30), (_) {
      _newDay();
      notifyListeners();
    });
    Timer.periodic(const Duration(seconds: 90), (_) => sync());
    feedWidget();
    sync();
  }

  /// Appli fermée, sans écran (Rafraichir.kt) : ce qui a changé ailleurs arrive au widget et aux alertes. Rien n'est
  /// écrit dans les données, ni ici ni dans le dépôt : l'appli, à son ouverture, fera comme si de rien n'était.
  Future<void> relire() async {
    _lecture = true;
    await _ouvrir();
    await agendas.relire();
    if (linked) {
      final (_, texte) = await _telecharger();
      if (texte != null) _merge(Doc.fromJson(jsonDecode(texte) as Map<String, dynamic>));
    }
    _newDay();
    await feedWidget();
  }

  bool _lecture = false;

  Future<void> _ouvrir() async {
    _prefs = await SharedPreferences.getInstance();
    repo = _prefs.getString('repo') ?? '';
    token = _prefs.getString('token') ?? '';
    agendaView = _prefs.getString('agendaView') ?? 'mois';
    openSections = (_prefs.getStringList('sections2') ?? ['doing']).toSet();
    themeMode = _prefs.getString('themeMode') ?? 'system';
    darkFrom = _prefs.getInt('darkFrom') ?? 19;
    lightFrom = _prefs.getInt('lightFrom') ?? 7;
    widgetOpacity = _prefs.getInt('widgetOpacity') ?? 100;
    widgetPrios = (_prefs.getStringList('widgetTodo') ?? ['0']).map(int.parse).toSet();
    shownPrios = (_prefs.getStringList('todoPrios') ?? ['0']).map(int.parse).toSet();
    final raw = _prefs.getString('doc');
    if (raw != null) {
      try {
        final d = Doc.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        tasks = d.tasks;
        schedule = d.schedule;
      } catch (_) {}
    }
  }

  void setAgendaView(String v) {
    agendaView = v;
    _prefs.setString('agendaView', v);
    notifyListeners();
  }

  void setThemeMode(String v) {
    themeMode = v;
    _prefs.setString('themeMode', v);
    notifyListeners();
  }

  /// Les réglages du widget vivent côté Android (on peut aussi les changer par un
  /// appui long sur le widget) : on les relit au démarrage et au retour dans l'appli.
  Future<void> loadWidgetConfig() async {
    if (kIsWeb) return;
    try {
      final c = await _widgetChannel.invokeMethod<Map>('config');
      if (c == null) {
        await _pushWidgetConfig(); // première fois : on y porte les réglages de l'appli
      } else {
        widgetOpacity = (c['alpha'] as num).toInt();
        widgetPrios = {for (final p in c['prios'] as List) (p as num).toInt()};
        notifyListeners();
      }
    } catch (_) {}
  }

  static const _widgetChannel = MethodChannel('bim/widget');

  /// Le « + » du widget qui vient d'ouvrir l'appli : « tache » ou « rappel ». Lu une seule fois ; null
  /// quand l'appli s'est ouverte autrement.
  Future<String?> widgetPlus() async {
    if (kIsWeb) return null;
    try {
      return await _widgetChannel.invokeMethod<String>('plus');
    } catch (_) {
      return null;
    }
  }

  Future<void> _pushWidgetConfig() async {
    try {
      await _widgetChannel
          .invokeMethod('setConfig', {'alpha': widgetOpacity, 'prios': widgetPrios.toList()..sort()});
    } catch (_) {}
  }

  void setWidgetOpacity(int v) {
    widgetOpacity = v.clamp(0, 100);
    _prefs.setInt('widgetOpacity', widgetOpacity);
    notifyListeners();
    _pushWidgetConfig();
  }

  /// Montre ou cache une priorité dans le widget (il en reste toujours au moins une).
  void toggleWidgetPrio(int p) {
    if (widgetPrios.contains(p)) {
      if (widgetPrios.length == 1) return;
      widgetPrios.remove(p);
    } else {
      widgetPrios.add(p);
    }
    _prefs.setStringList('widgetTodo', [for (final x in widgetPrios) '$x']);
    notifyListeners();
    _pushWidgetConfig();
  }

  bool get linked => repo.isNotEmpty && token.isNotEmpty;

  /// Relié, et la dernière synchro est passée ; sinon `offWhy` dit pourquoi.
  bool get connected => linked && syncState != 'error';
  String get offWhy =>
      linked ? syncError : 'Pas encore relié : les tâches restent sur cet appareil.';

  Future<void> setLink(String r, String t) async {
    repo = r.trim();
    token = t.trim();
    await _prefs.setString('repo', repo);
    await _prefs.setString('token', token);
    syncState = linked ? 'sync' : 'off';
    notifyListeners();
    await sync();
  }

  // ---- Lecture ----

  /// Ordre : priorité (P0 d'abord), puis le rang (ordre d'ajout, ou celui choisi en glissant).
  static int _order(Task a, Task b) {
    final p = a.priority.compareTo(b.priority);
    return p != 0 ? p : a.rank.compareTo(b.rank);
  }

  /// Range une tâche dans un couloir de priorité, entre deux voisines du même couloir.
  void placeTask(Task t, int priority, Task? prev, Task? next) {
    t.priority = priority.clamp(0, 3);
    final lo = prev?.rank, hi = next?.rank;
    if (lo != null && hi != null) {
      t.rank = (lo + hi) / 2;
    } else if (lo != null) {
      t.rank = lo + 1;
    } else if (hi != null) {
      t.rank = hi - 1;
    }
    touch(t);
  }

  /// Déplace une tâche dans une liste affichée. Glissée parmi des tâches d'une autre
  /// priorité, elle prend cette priorité : la liste reste rangée par priorité.
  void moveTask(List<Task> list, int from, int to) {
    if (from == to) return;
    final l = [...list];
    final t = l.removeAt(from);
    l.insert(to, t);
    final prev = to > 0 ? l[to - 1] : null;
    final next = to < l.length - 1 ? l[to + 1] : null;
    if (prev != null && t.priority < prev.priority) {
      t.priority = prev.priority;
    } else if (next != null && t.priority > next.priority) {
      t.priority = next.priority;
    }
    final lo = prev != null && prev.priority == t.priority ? prev.rank : null;
    final hi = next != null && next.priority == t.priority ? next.rank : null;
    if (lo != null && hi != null) {
      t.rank = (lo + hi) / 2;
    } else if (lo != null) {
      t.rank = lo + 1;
    } else if (hi != null) {
      t.rank = hi - 1;
    }
    touch(t);
  }

  /// Toutes les tâches ouvertes, Parking compris.
  List<Task> get openTasks => tasks.where((t) => t.open).toList()..sort(_order);

  /// Les tâches choisies pour aujourd'hui (3 au maximum), faites ou non.
  List<Task> get picks =>
      tasks.where((t) => !t.deleted && t.pickedToday).toList()..sort(_order);

  /// Celles qu'il reste à faire aujourd'hui.
  List<Task> get todayTodo => picks.where((t) => t.open && !t.parked).toList();

  /// Appels et entretiens de mission : ils passent devant tout.
  List<Task> get calls => openTasks.where((t) => t.call && !t.parked).toList();

  /// Ce qu'on peut encore choisir pour aujourd'hui.
  List<Task> get pickable =>
      openTasks.where((t) => !t.parked && !t.pickedToday && !t.call).toList();

  bool get canPick => picks.length < 3;

  // ---- Sprints d'une semaine (lundi → dimanche) ----

  String get thisMonday => ymd(Schedule.mondayOf(DateTime.now()));

  bool closed(String s) => schedule.closures[s]?['closedAt'] != null;

  /// Le sprint en cours : celui de la semaine, ou le suivant une fois celui-ci clôturé.
  String get current {
    var m = Schedule.mondayOf(DateTime.now());
    while (closed(ymd(m))) {
      m = DateTime(m.year, m.month, m.day + 7);
    }
    return ymd(m);
  }

  /// Un sprint passé reste ouvert tant qu'il n'est pas clôturé : rien n'est reporté tout seul.
  bool _late(String s) =>
      s.compareTo(thisMonday) < 0 &&
      !closed(s) &&
      schedule.sprints.contains(s) &&
      tasks.any((t) => !t.deleted && t.sprint == s);

  /// Le sprint d'une tâche ; une fois le sprint clôturé, elle n'y est plus rangée.
  String? sprintOf(Task t) {
    final s = t.sprint;
    if (s == null || closed(s)) return null;
    return s.compareTo(thisMonday) >= 0 || _late(s) ? s : null;
  }

  /// Sprints à clôturer, en cours et à venir.
  List<String> get sprints => schedule.sprints
      .where((s) => !closed(s) && (s.compareTo(thisMonday) >= 0 || _late(s)))
      .toSet()
      .toList()
    ..sort();

  /// Le dernier sprint passé qu'il reste à clôturer : le sprint en cours passe à la semaine
  /// suivante tout seul, mais un sprint fini sans bilan doit se rappeler à nous.
  String? get lateSprint {
    final late = schedule.sprints.where(_late).toList()..sort();
    return late.isEmpty ? null : late.last;
  }

  /// Sprints clôturés, le plus récent d'abord.
  List<String> get closedSprints =>
      schedule.closures.keys.where(closed).toList()..sort((a, b) => b.compareTo(a));

  int closedPoints(String s) => ((schedule.closures[s]?['points'] ?? 0) as num).toInt();

  /// Vélocité : moyenne des points faits sur les 3 derniers sprints clôturés (null sans clôture).
  double? get velocity {
    final last = closedSprints.take(3).toList();
    if (last.isEmpty) return null;
    return last.fold(0, (a, s) => a + closedPoints(s)) / last.length;
  }

  /// « moyenne des 3 derniers sprints : 42 », vide sans sprint clôturé.
  String get velocityLabel {
    final v = velocity;
    if (v == null) return '';
    final n = closedSprints.take(3).length;
    final x = v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');
    return n == 1 ? 'dernier sprint : $x' : 'moyenne des $n derniers sprints : $x';
  }

  String nextSprint(String s) {
    var m = dateOf(s);
    do {
      m = DateTime(m.year, m.month, m.day + 7);
    } while (closed(ymd(m)));
    return ymd(m);
  }

  /// Catégories de points du bilan (les deux types de vidéo comptent ensemble).
  static const bilanCats = ['Rue', 'Vidéo', 'Short', 'Rangement', 'Récap', 'Échauffement'];
  static String bilanCat(Task t) => switch (t.kindOf) {
        'rue' => 'Rue',
        'paris' || 'montee' => 'Vidéo',
        'short' => 'Short',
        'rangement' => 'Rangement',
        'recap' => 'Récap',
        'echauffement' => 'Échauffement',
        _ => '',
      };

  /// Tâches d'un sprint : terminées pour de bon, et les autres (ouvertes, ou cochées
  /// alors qu'il reste des sous-tâches).
  List<Task> sprintComplete(String s) =>
      tasks.where((t) => !t.deleted && t.sprint == s && t.complete).toList()..sort(_order);
  List<Task> sprintUnfinished(String s) => tasks
      .where((t) => !t.deleted && t.sprint == s && !t.complete && t.status != 'dropped')
      .toList()
    ..sort(_order);

  /// Le bilan d'un sprint tel qu'il serait figé avec ces choix (tâche → report | parking | drop).
  /// Pas de points partiels : seule une tâche terminée pour de bon rapporte.
  Map<String, dynamic> closureDraft(String s, Map<String, String> choices) {
    final done = sprintComplete(s);
    final rest = sprintUnfinished(s);
    final byCat = {for (final c in bilanCats) c: 0};
    for (final t in done) {
      final c = bilanCat(t);
      if (c.isNotEmpty) byCat[c] = byCat[c]! + plannedOf(t);
    }
    List<Map<String, dynamic>> pick(String what) => [
          for (final t in rest)
            if (choices[t.id] == what) {'id': t.id, 'title': t.title}
        ];
    final points = byCat.values.fold(0, (a, b) => a + b);
    return {
      'target': targetOf(s),
      'points': points,
      'byCat': byCat,
      'done': [
        for (final t in done)
          {'id': t.id, 'title': t.title, 'points': plannedOf(t), if (t.result.isNotEmpty) 'result': t.result}
      ],
      'carried': pick('report'),
      'parked': pick('parking'),
      'dropped': pick('drop'),
      // Score santé de la semaine : gardé à côté, jamais ajouté aux points.
      'sante': healthIn(s),
    };
  }

  /// Clôture : fige le bilan, applique le choix fait pour chaque tâche non terminée,
  /// crée le sprint suivant s'il manque.
  void closeSprint(String s, Map<String, String> choices, Map<String, int> prios,
      {String keep = '', String decisions = ''}) {
    final rest = sprintUnfinished(s);
    if (closed(s) || rest.any((t) => !choices.containsKey(t.id))) return;
    final now = nowMs();
    final next = nextSprint(s);
    final bilan = closureDraft(s, choices);
    for (final t in rest) {
      switch (choices[t.id]) {
        case 'report':
          t.sprint = next;
          t.priority = (prios[t.id] ?? t.priority).clamp(0, 3);
          t.meta['reports'] = t.reports + 1;
          t.meta['reporteDe'] = s;
          // Cochée sans ses sous-tâches : elle redevient à faire dans le sprint suivant.
          if (t.status == 'done') {
            t.status = 'todo';
            t.doneAt = null;
            t.archived = false;
          }
        case 'parking':
          t.domain = 'Parking';
          t.priority = 3;
          t.sprint = null;
          t.pickedOn = null;
          t.call = false;
          if (t.status == 'done') {
            t.status = 'todo';
            t.doneAt = null;
            t.archived = false;
          }
        default:
          t.status = 'dropped';
          t.archived = true;
          t.pickedOn = null;
      }
      t.updatedAt = now;
    }
    if (!schedule.sprints.contains(next)) schedule.sprints.add(next);
    schedule.closures[s] = {
      ...bilan,
      'closedAt': now,
      'at': now,
      'next': next,
      'keep': keep.trim(),
      'decisions': decisions.trim(),
    };
    _saveSchedule();
  }

  /// Rouvre un sprint clôturé : son bilan n'est plus figé. Les tâches reportées,
  /// mises au parking ou abandonnées restent où la clôture les a mises.
  void reopenSprint(String s) {
    if (!closed(s)) return;
    schedule.closures[s] = {'reopenedAt': nowMs(), 'at': nowMs()};
    _saveSchedule();
  }

  List<Task> sprintTasks(String s) =>
      openTasks.where((t) => !t.parked && sprintOf(t) == s).toList();

  /// Tâches du sprint déjà terminées.
  int sprintDone(String s) =>
      tasks.where((t) => !t.deleted && t.status == 'done' && t.sprint == s).length;

  /// Crée le prochain sprint qui n'existe pas encore (cette semaine d'abord).
  void createSprint() {
    var m = Schedule.mondayOf(DateTime.now());
    while (schedule.sprints.contains(ymd(m))) {
      m = DateTime(m.year, m.month, m.day + 7);
    }
    schedule.sprints.add(ymd(m));
    _saveSchedule();
  }

  void setSprint(Task t, String? s) {
    t.sprint = s;
    touch(t);
  }

  /// Ce que Maintenant déroule : appels et entretiens, tâches choisies pour aujourd'hui,
  /// puis le reste du sprint en cours par priorité.
  List<Task> get queue {
    final out = <Task>[...calls, ...todayTodo.where((t) => !t.call)];
    for (final t in sprintTasks(current)) {
      if (!out.contains(t)) out.add(t);
    }
    return out;
  }

  // ---- Tâches qui reviennent ----

  /// Ce qui est attendu aujourd'hui : les tâches qui reviennent ce jour-là, et les tâches
  /// simples encore ouvertes. Les appels passent devant.
  /// Vrai si la semaine de ce jour-là est une semaine avec les enfants.
  bool kidsOn(DateTime d) =>
      schedule.nameOf(schedule.weekOf(d)).toLowerCase().contains('avec');

  /// Le To do. Deux sortes de tâches s'y côtoient : les éphémères, qui reviennent ce jour-là
  /// et repartent le soir (le micro-trottoir du jour), et les persistantes, qui restent tant
  /// qu'elles ne sont pas faites (la compta). Rien n'attend ailleurs : il n'y a pas de
  /// « plus tard ». Ce qui est fait s'en va aussitôt : on le retrouve dans l'historique.
  /// D'abord Today : les appels, ce qui arrive à échéance, ce qui revient, ce qu'il a mis dans
  /// sa journée. Puis To do, par priorité (P0 à P3) ; dans chacune, ce qui a une date, par
  /// échéance, puis le reste ; le parking ferme la marche. `stays` dit de quel côté est une tâche.
  List<Task> todayTasks([DateTime? day]) {
    final d = day ?? DateTime.now();
    final back = <Task>[];
    final rep = <Task>[];
    for (final t in tasks) {
      if (t.deleted) continue;
      if (t.repeats) {
        if (t.dueOn(d, kids: kidsOn(d)) && !t.skippedOn(d) && !isDone(t, d)) rep.add(t);
        continue;
      }
      if (t.open) back.add(t);
    }
    int rank(Task t) => t.call ? 0 : (t.parked ? 3 : (t.runs ? 1 : 2));
    int line(Task a, Task b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      if (a.runs && b.runs && a.deadline != b.deadline) return a.deadline.compareTo(b.deadline);
      return _order(a, b);
    }

    back.sort(line);
    rep.sort(_order);
    final now = back.where((t) => !stays(t));
    return [
      ...now.where((t) => t.call || pressing(t)),
      ...rep,
      ...now.where((t) => !t.call && !pressing(t)),
      ...back.where(stays).toList()
        ..sort((a, b) => a.prio != b.prio ? a.prio.compareTo(b.prio) : line(a, b)),
    ];
  }

  /// Son dernier jour est là, ou passé.
  static bool pressing(Task t) => t.runs && t.daysLeft(DateTime.now()) <= 0;

  /// Today ou To do ? Today : ce qui revient ce jour-là, un appel, ce qui arrive à échéance, et
  /// ce qu'il a mis lui-même dans sa journée. To do : tout le reste, à faire à terme. Une tâche
  /// mise dans la journée et pas faite retourne d'elle-même dans To do le lendemain.
  static bool dansTodo(Task t, DateTime d) => t.open && !t.repeats && !t.call &&
      (t.pickedOn ?? '').compareTo(ymd(d)) < 0 && !(t.runs && t.daysLeft(d) <= 0);

  static bool stays(Task t) => !t.repeats && !t.call && !t.pickedToday && !pressing(t);

  /// Le prochain jour où une tâche qui revient est attendue, aujourd'hui compris si elle n'est
  /// pas faite. Null : elle ne revient plus (ses dates sont toutes passées).
  DateTime? nextDue(Task t) {
    final n = DateTime.now();
    for (var i = 0; i <= 366; i++) {
      final d = DateTime(n.year, n.month, n.day + i);
      if (t.dueOn(d, kids: kidsOn(d)) && !t.skippedOn(d) && !(i == 0 && isDone(t, d))) return d;
    }
    return null;
  }

  /// Ajoute ou retire un jour de la semaine à une tâche qui revient ; `kids` : ceux des
  /// semaines avec les enfants. Il en reste toujours un : sans aucun jour, elle ne reviendrait
  /// plus, sans que rien ne le dise. Avec les enfants, on peut tout retirer : elle ne vient pas.
  void flipDay(Task t, int day, {bool kids = false}) {
    final l = (kids ? t.repeatKidDays : t.repeatDays).toList();
    l.contains(day) ? l.remove(day) : l.add(day);
    if (kids) {
      t.repeatKidDays = l;
    } else {
      if (l.isEmpty) return;
      t.meta['jours'] = l..sort();
    }
    touch(t);
  }

  /// Pose la date limite d'une tâche (aaaa-mm-jj), ou la retire (vide).
  void setDeadline(Task t, String day) {
    day.length == 10 ? t.meta['avant'] = day : t.meta.remove('avant');
    touch(t);
  }

  // ---- À venir ----

  /// Ce qui est prévu un jour à venir, tel qu'il se lira dans Today ce matin-là : ce qui revient, ce
  /// qu'il y a posé lui-même, ce qui arrive à échéance.
  List<Task> prevuLe(DateTime d) {
    final jour = ymd(d);
    final l = [
      for (final t in todayTasks(d))
        if (t.meta['apercuIdees'] != true &&
            (t.repeats || t.pickedOn == jour || (t.runs && t.deadline == jour))) t
    ];
    return [for (var p = 0; p <= 3; p++) for (final t in l) if (t.prio == p) t];
  }

  /// Y a-t-il quelque chose de choisi ce jour-là, au-delà de ce qui revient tout seul ?
  bool prepare(DateTime d) => tasks.any((t) =>
      !t.deleted &&
      (t.repeats ? t.prepareeLe(d) : t.open && t.pickedOn == ymd(d)));

  /// Choisit les thèmes d'une tâche qui revient, pour un jour.
  void prevoir(Task t, DateTime d, Iterable<String> themes) {
    t.prevoir(d, themes);
    touch(t);
  }

  /// Pose une tâche simple un jour, à une heure : elle entrera d'elle-même dans Today ce matin-là.
  void poserLe(Task t, DateTime? d, {int? heure}) {
    final avant = t.pickedOn;
    if (avant != null && (d == null || avant != ymd(d))) _oublierHeure(t, avant);
    t.pickedOn = d == null ? null : ymd(d);
    if (d != null && heure != null) _heureLe(t, d, heure);
    touch(t);
  }

  /// Met une tâche dans la journée, ou l'en retire.
  void toggleToday(Task t, {int? heure}) =>
      poserLe(t, t.pickedToday ? null : DateTime.now(), heure: heure);

  // ---- La journée, heure par heure (heures.dart) ----

  /// Tout ce que porte un jour : ses tâches à leur heure, et ce que l'agenda y ajoute.
  List<Ligne> journee([DateTime? day]) {
    final d = day ?? DateTime.now(), jour = ymd(d), auj = jour == ymd(DateTime.now());
    final faites = <Task>[], retirees = <Task>[], cochees = <String>{};
    for (final t in tasks) {
      if (t.deleted) continue;
      final faite = t.repeats
          ? isDone(t, d)
          : t.status == 'done' && t.doneAt != null && ymd(DateTime.fromMillisecondsSinceEpoch(t.doneAt!)) == jour;
      if (t.meta['agenda'] != null) {
        if (faite) cochees.add('${t.meta['agenda']}');
      } else if (faite) {
        faites.add(t);
      } else if (t.repeats && t.skippedOn(d)) {
        retirees.add(t);
      }
    }
    return composerJour(d,
        agenda: schedule,
        restent: auj
            ? [for (final t in todayTasks()) if (!stays(t) && t.meta['apercuIdees'] != true) t]
            : prevuLe(d),
        faites: faites,
        retirees: retirees,
        google: agendas.on(d),
        rappels: auj ? remindersToday : schedule.remindersOn(d),
        cochees: cochees);
  }

  void _heureLe(Task t, DateTime d, int heure) {
    final vieux = ymd(DateTime.now().subtract(const Duration(days: 7)));
    t.meta['heures'] = {
      for (final e in t.heures.entries) if (e.key.compareTo(vieux) >= 0) e.key: e.value,
      ymd(d): heure,
    };
  }

  void _oublierHeure(Task t, String jour) {
    final l = t.heures..remove(jour);
    l.isEmpty ? t.meta.remove('heures') : t.meta['heures'] = l;
  }

  /// Donne son heure à une tâche, ce jour-là seulement ou `toujours` (son habitude, si elle revient).
  /// Rend de quoi revenir en arrière.
  VoidCallback poserHeure(Task t, DateTime d, int heure, {bool toujours = false}) {
    final avant = (t.meta['heure'], t.meta['heures']);
    if (toujours && t.repeats) {
      t.meta['heure'] = heure;
      _oublierHeure(t, ymd(d));
    } else {
      _heureLe(t, d, heure);
    }
    touch(t);
    return () {
      avant.$1 == null ? t.meta.remove('heure') : t.meta['heure'] = avant.$1;
      avant.$2 == null ? t.meta.remove('heures') : t.meta['heures'] = avant.$2;
      touch(t);
    };
  }

  /// Combien de temps elle prend, et si elle compte dans les huit heures de travail. Rend de quoi revenir.
  VoidCallback reglerDuree(Task t, int duree, bool travail, [DateTime? jour]) {
    final retour = _retourMeta(t);
    final dates = t.meta['durees'] as Map?;
    if (jour != null && dates != null && dates.containsKey(ymd(jour))) {
      dates[ymd(jour)] = duree;
    } else {
      t.meta['duree'] = duree;
    }
    // Ce qu'elle serait d'elle-même ne s'écrit pas.
    t.meta.remove('travail');
    if (t.travail != travail) t.meta['travail'] = travail;
    touch(t);
    return retour;
  }

  /// Ce que la tâche porte maintenant, à remettre tel quel.
  VoidCallback _retourMeta(Task t) {
    final avant = jsonEncode(t.meta);
    return () {
      t.meta = jsonDecode(avant) as Map<String, dynamic>;
      touch(t);
    };
  }

  /// La même chose pour une date de l'agenda.
  VoidCallback reglerDate(Map<String, dynamic> e, {required int duree, required bool travail}) {
    final id = e['id'], avant = (e['duree'], e['travail']);
    e['duree'] = duree;
    e['travail'] = travail;
    e['at'] = nowMs();
    _saveSchedule();
    return () {
      final x = schedule.events.where((x) => x['id'] == id).firstOrNull;
      if (x == null) return;
      avant.$1 == null ? x.remove('duree') : x['duree'] = avant.$1;
      avant.$2 == null ? x.remove('travail') : x['travail'] = avant.$2;
      x['at'] = nowMs();
      _saveSchedule();
    };
  }

  /// Cette date et celles du même nom qui la suivent (« Réveil », jour après jour).
  List<Map<String, dynamic>> datesPareilles(Map<String, dynamic> e) {
    String nom(Map<String, dynamic> x) => sansAccents(nomEtDetail('${x['label']}').$1);
    return [
      for (final x in schedule.events)
        if (x['tag'] != true &&
            x['rappel'] != true &&
            x['retire'] != true &&
            '${x['date']}'.compareTo('${e['date']}') >= 0 &&
            nom(x) == nom(e))
          x
    ];
  }

  /// Retire des dates de l'agenda. Elles y restent écrites, marquées : effacées, elles reviendraient d'un autre
  /// appareil, et ce qui avait son heure chez elles la perdrait. Rend de quoi revenir en arrière.
  VoidCallback retirerDates(List<Map<String, dynamic>> l) {
    final ids = {for (final e in l) e['id']};
    void marquer(bool retire) {
      for (final x in schedule.events.where((x) => ids.contains(x['id']))) {
        retire ? x['retire'] = true : x.remove('retire');
        x['at'] = nowMs();
      }
      _saveSchedule();
    }

    marquer(true);
    return () => marquer(false);
  }

  /// Met une ligne à une heure ; ce qui s'y trouvait passe après (`poser`, heures.dart). `toujours` : son
  /// habitude, si elle revient ; d'office quand elle n'avait pas encore d'heure. L'habitude garde l'heure
  /// choisie, ce jour-là prend celle où il y a de la place. Null si rien n'a bougé.
  Mise? mettre(Ligne x, DateTime d, int heure, {bool? toujours}) {
    final t = x.tache;
    final habitude = t?.repeats == true && (toujours ?? x.debut == null);
    final retours = <VoidCallback?>[
      if (t == null)
        placer(x, d, heure)
      else if (habitude || heure != x.debut)
        poserHeure(t, d, heure, toujours: habitude),
    ];
    // Relue une fois à sa place : une tâche qui entre dans le jour y prend la ligne d'agenda qui la nomme.
    final l = journee(d), ici = l.where((y) => y.cle == x.cle).firstOrNull;
    var suite = <(String, int)>[];
    if (ici != null && ici.placee) {
      final p = poser(l, ici, heure);
      suite = [for (final y in l) if (p.suite[y.cle] case final h?) (y.nom, h)];
      heure = p.heure;
      if (heure != ici.debut) retours.add(t != null ? poserHeure(t, d, heure) : placer(ici, d, heure));
      retours.addAll([for (final y in l) if (p.suite[y.cle] case final h?) placer(y, d, h)]);
    }
    if (retours.every((f) => f == null)) return null;
    return (
      heure: heure,
      suite: suite,
      undo: () {
        for (final f in retours.reversed) {
          f?.call();
        }
      }
    );
  }

  /// Met une tâche qui se refait un jour précis, avec son heure et son thème, même hors de ses jours. `quitte` :
  /// le jour d'où elle part, si elle change de jour ; elle y reviendra la fois d'après. `seule` : elle prend une place
  /// qui vient de se libérer, rien d'autre ne bouge. Une face cam déjà faite un autre jour se rouvre.
  Mise prevoirA(Task t, DateTime d, int heure,
      {Iterable<String> themes = const [], DateTime? quitte, bool seule = false}) {
    final retour = _retourMeta(t), etat = (t.pickedOn, t.status, t.doneAt, t.archived);
    if (quitte != null) {
      final jour = ymd(quitte), long = (t.meta['durees'] as Map?)?[jour];
      t.prevoir(quitte, const []);
      if (t.repeats) t.meta['sauf'] = {...t.skipped, jour}.toList()..sort();
      _oublierHeure(t, jour);
      if (long != null) t.meta['durees'] = {...t.meta['durees'] as Map, ymd(d): long}..remove(jour);
    }
    if (t.skippedOn(d)) remettreLe(t, d);
    t.prevoir(d, themes);
    if (t.repeats) {
      if (!t.dueOn(d, kids: kidsOn(d))) t.ajouterLe(d);
    } else {
      if (t.status == 'done') {
        t.status = 'todo';
        t.doneAt = null;
        t.archived = false;
      }
      t.pickedOn = ymd(d);
    }
    touch(t);
    if (seule) poserHeure(t, d, heure, toujours: false);
    final m = seule ? null : mettre(aPlacer(t, d), d, heure, toujours: false);
    return (
      heure: m?.heure ?? heure,
      suite: m?.suite ?? const [],
      undo: () {
        m?.undo();
        t.pickedOn = etat.$1;
        t.status = etat.$2;
        t.doneAt = etat.$3;
        t.archived = etat.$4;
        retour();
      }
    );
  }

  /// Met une activité de l'agenda (la musculation) dans un jour où elle n'est pas, ce jour-là seulement.
  Mise ajouterBloc(Ligne x, DateTime d, int heure, {int? duree}) {
    final m = deplacer(x, d, heure, duree: duree);
    return (
      heure: m.heure,
      suite: m.suite,
      undo: () {
        m.undo();
        skipDay(x.bloc!);
      }
    );
  }

  /// Change une date ou un rappel de l'agenda ; un réglage à null s'en va.
  void _changer(Object? id, Map<String, dynamic> valeurs) {
    final x = schedule.events.where((x) => x['id'] == id).firstOrNull;
    if (x == null) return;
    valeurs.forEach((k, v) => v == null ? x.remove(k) : x[k] = v);
    x['at'] = nowMs();
    _saveSchedule();
  }

  /// Met une ligne d'agenda un autre jour, à une heure, cette fois-ci seulement : un bloc garde son créneau et ses
  /// autres jours, une date laisse sa place en creux, un rappel qui revient repart à son passage suivant. Une date ne
  /// se recopie jamais : la fusion ne garde que celles du dépôt. Même retour que `mettre`.
  Mise deplacer(Ligne x, DateTime d, int heure, {int? duree, bool? travail}) {
    final jour = ymd(d), long = duree ?? x.duree, compte = travail ?? x.travail;
    var cle = x.cle;
    final VoidCallback retour;
    if (x.bloc case final o?) {
      move(o, jour, heure, duree: long);
      retour = () => move(o, o.date, o.start, duree: o.end - o.start);
    } else {
      final e = x.fiche!, id = e['id'];
      Map<String, dynamic> avant(List<String> l) => {for (final k in l) k: e[k]};
      if (x.sorte == Sorte.date) {
        final la = avant(['date', 'start', 'start0', 'date0', 'duree', 'travail']), chez = e['date0'] ?? e['date'];
        _changer(id, {
          'date': jour,
          'start': heure,
          'start0': e['start0'] ?? e['start'],
          'date0': jour == chez ? null : chez,
          'duree': jour == la['date'] && long == x.duree ? la['duree'] : long,
          'travail': compte == x.travail ? la['travail'] : compte,
        });
        retour = () => _changer(id, la);
      } else if ('${e['repeat'] ?? ''}'.isNotEmpty) {
        final la = avant(['date']);
        final seul = saveReminder(null, '${e['label']}', d, heure, genre: e['genre'] as String?, tel: e['tel'] as String?);
        cle = 'r:${seul['id']}';
        _changer(id, {'date': nextPass(e)});
        retour = () {
          removeReminder(seul);
          _changer(id, la);
        };
      } else {
        final la = avant(['date', 'start', 'done']);
        _changer(id, {'date': jour, 'start': heure, 'done': false});
        retour = () => _changer(id, la);
      }
    }
    final ici = journee(d).where((y) => y.cle == cle).firstOrNull;
    final m = ici == null ? null : mettre(ici, d, heure);
    return (
      heure: m?.heure ?? heure,
      suite: m?.suite ?? const [],
      undo: () {
        m?.undo();
        retour();
      }
    );
  }

  /// Met [y] à la place de [x], ce jour-là seulement. Déjà placées toutes les deux, elles échangent leur heure. Sinon
  /// [x] s'en va (elle reviendra la fois d'après, ou retourne dans To do), et [y] prend son heure, et le temps qu'elle
  /// avait si elle n'en a pas à elle. Même retour que `mettre`.
  Mise echanger(Ligne x, Ligne y, DateTime d, [DateTime? now]) {
    final jour = ymd(d), jours = journee(d), avant = {for (final l in jours) l.cle: l.debut};
    final retours = <VoidCallback?>[];
    // Seul ce qui dépasse de la place prise pousse la suite ; sans place à prendre, elle se pose comme une autre.
    void installer(Ligne l, int? place) {
      final la = journee(d), ici = la.where((z) => z.cle == l.cle).firstOrNull;
      if (ici == null || !ici.placee) return;
      if (place == null) return retours.add(mettre(ici, d, ici.debut!)?.undo);
      final suite = deborder(la, ici, place);
      retours.addAll([for (final z in la) if (suite[z.cle] case final h?) placer(z, d, h)]);
    }

    if (croisent(jours, x, y, d, now)) {
      retours.addAll([placer(x, d, y.debut!), placer(y, d, x.debut!)]);
      if (x.debut! < y.debut!) {
        installer(y, x.duree);
        installer(x, y.duree);
      } else {
        installer(x, y.duree);
        installer(y, x.duree);
      }
    } else {
      retours.add(switch (x.sorte) {
        Sorte.tache => retirerDu(x.tache!, d),
        Sorte.bloc => () {
            skipDay(x.bloc!);
            return () => unskipDay(x.bloc!);
          }(),
        _ => retirerDates([x.fiche!]),
      });
      final t = y.tache, la = journee(d);
      final heure = x.debut ?? (t == null ? heureAilleurs(la, y, d) : heureProposee(la, journee(), t, d));
      final ici = avant[y.cle] != null; // déjà dans la journée, à une heure passée
      if (t == null && ici) {
        retours.add(placer(y, d, heure));
      } else if (t == null) {
        move(y.bloc!, jour, heure);
        retours.add(() => skipDay(y.bloc!));
      } else {
        final retour = _retourMeta(t), pose = t.pickedOn;
        retours.add(() {
          t.pickedOn = pose;
          retour();
        });
        final durees = (t.meta['durees'] as Map?)?.cast<String, dynamic>();
        if (!ici && t.duree == null && durees?[jour] == null && x.duree > 0) t.meta['durees'] = {...?durees, jour: x.duree};
        t.seRefait ? retours.add(prevoirA(t, d, heure, themes: t.themesPoses(d), seule: x.placee).undo) : poserLe(t, d, heure: heure);
      }
      installer(y, x.placee ? x.duree : null);
    }
    final apres = journee(d);
    return (
      heure: apres.where((l) => l.cle == y.cle).firstOrNull?.debut ?? x.debut ?? 0,
      suite: [
        for (final l in apres)
          if (l.cle != y.cle && l.placee && avant.containsKey(l.cle) && avant[l.cle] != l.debut) (l.nom, l.debut!)
      ],
      undo: () {
        for (final f in retours.reversed) {
          f?.call();
        }
      }
    );
  }

  /// Une ligne de la journée change d'heure, ce jour-là. Un événement Google et un repère ne se
  /// déplacent pas d'ici. Une tâche qui revient et n'avait pas d'heure la garde pour les fois suivantes.
  /// Rend de quoi revenir en arrière.
  VoidCallback? placer(Ligne l, DateTime d, int heure) {
    if (l.debut == heure) return null;
    switch (l.sorte) {
      case Sorte.tache:
        return poserHeure(l.tache!, d, heure, toujours: l.tache!.repeats && l.debut == null);
      case Sorte.bloc:
        final o = l.bloc!;
        void a(int debut) {
          schedule.moves.removeWhere((m) => m['key'] == o.key);
          schedule.moves.add({'key': o.key, 'toDate': o.date, 'toStart': debut, 'duree': o.end - o.start, 'at': nowMs()});
          _saveSchedule();
        }
        a(heure);
        return () => a(o.start);
      case Sorte.date:
        final e = l.fiche!, avant = (e['start'], e['start0']);
        // Son heure de départ reste connue : c'est elle qui dit combien de temps elle durait.
        e['start0'] ??= e['start'];
        e['start'] = heure;
        e['at'] = nowMs();
        _saveSchedule();
        return () {
          final x = schedule.events.where((x) => x['id'] == e['id']).firstOrNull;
          if (x == null) return;
          x['start'] = avant.$1;
          avant.$2 == null ? x.remove('start0') : x['start0'] = avant.$2;
          x['at'] = nowMs();
          _saveSchedule();
        };
      case Sorte.rappel:
        final id = l.fiche!['id'], avant = l.fiche!['start'];
        void a(num debut) {
          final x = schedule.events.where((x) => x['id'] == id).firstOrNull;
          if (x == null) return;
          x['start'] = debut;
          x['at'] = nowMs();
          _saveSchedule();
        }
        a(heure);
        return () => a(avant as num);
      case Sorte.google || Sorte.repere:
        return null;
    }
  }

  /// Allonge ou raccourcit une ligne ; ce qui déborde pousse la suite. Null si ça ne tient pas.
  VoidCallback? etirer(Ligne x, DateTime d, int minutes) {
    final lignes = journee(d);
    final ligne = lignes.where((y) => y.cle == x.cle).firstOrNull;
    if (ligne == null || ligne.debut != x.debut || ligne.duree != x.duree || minutes == x.duree) return null;
    final heures = cascade(lignes, ligne, minutes);
    if (heures == null) return null;
    final t = ligne.tache, o = ligne.bloc;
    late VoidCallback retour;
    if (t != null) {
      final avant = t.meta['durees'] as Map?;
      t.meta['durees'] = <String, dynamic>{...?avant?.cast<String, dynamic>(), ymd(d): minutes};
      touch(t);
      retour = () {
        avant == null ? t.meta.remove('durees') : t.meta['durees'] = avant;
        touch(t);
      };
    } else if (o != null) {
      void appliquer(int duree) {
        schedule.moves.removeWhere((m) => m['key'] == o.key);
        schedule.moves.add({'key': o.key, 'toDate': o.date, 'toStart': o.start, 'duree': duree, 'at': nowMs()});
        _saveSchedule();
      }
      appliquer(minutes);
      retour = () => appliquer(o.end - o.start);
    } else {
      final e = ligne.fiche!, avant = e['duree'];
      void appliquer(int? duree) {
        final cible = schedule.events.where((v) => v['id'] == e['id']).firstOrNull;
        if (cible == null) return;
        duree == null ? cible.remove('duree') : cible['duree'] = duree;
        cible['at'] = nowMs();
        _saveSchedule();
      }
      appliquer(minutes);
      retour = () => appliquer(avant as int?);
    }
    final annuler = [for (final y in lignes) if (heures.containsKey(y.cle)) placer(y,d,heures[y.cle]!)];
    return () {
      for (final f in annuler.reversed) { f?.call(); }
      retour();
    };
  }

  /// La journée commence plus tard (ou plus tôt) : tout ce qui reste glisse. Rend de quoi revenir.
  VoidCallback decalerA(DateTime d, int debut) {
    final l = journee(d), heures = decaler(l, debut);
    final retours = [for (final x in l) if (heures[x.cle] != null) placer(x, d, heures[x.cle]!)];
    return () {
      for (final r in retours) {
        r?.call();
      }
    };
  }

  /// Coche une ligne d'agenda (un bloc, une date, un événement) : elle devient une tâche faite, dans
  /// l'historique comme les autres. Le repos n'y rapporte rien. Rend de quoi revenir.
  VoidCallback cocherLigne(Ligne l, DateTime d) {
    final id = 'agenda-${l.cle}';
    var t = tasks.where((t) => t.id == id).firstOrNull;
    if (t == null) {
      t = Task(
          id: id,
          title: l.detail.isEmpty ? l.nom : '${l.nom} · ${l.detail}',
          domain: !l.travail
              ? 'Personnel'
              : switch (l.sujet) {
                  'theatre' || 'repet' || 'promo' => 'Destiny',
                  'mission' || 'code' || 'appel' || 'bilan' || 'admin' => 'Mission',
                  _ => 'Contenu',
                },
          priority: 2,
          source: 'Agenda',
          meta: {'agenda': l.cle, 'icone': l.sujet, if (!l.travail) 'points': 0});
      t.rank = tasks.fold<double>(0, (m, x) => x.rank > m ? x.rank : m) + 1;
      tasks.add(t);
    }
    t.deleted = false;
    t.status = 'done';
    t.doneAt = ymd(d) == ymd(DateTime.now()) ? nowMs() : _noon(ymd(d));
    touch(t);
    return () => remove(t!);
  }

  /// Peut-elle quitter Today sans disparaître ? Un appel ou une échéance du jour, non.
  bool canSkip(Task t) => t.repeats || (t.pickedToday && !t.call && !pressing(t));

  /// « Pas aujourd'hui ».
  VoidCallback skipToday(Task t) => retirerDu(t, DateTime.now());

  /// Retire une tâche d'un seul jour, aujourd'hui ou à venir : ce qui revient saute ce jour et
  /// reviendra au prochain ; une tâche posée ou à échéance ce jour-là retourne dans To do, sans date.
  /// Rend de quoi revenir en arrière.
  VoidCallback retirerDu(Task t, DateTime d) {
    final jour = ymd(d);
    if (t.repeats) {
      t.meta['sauf'] = {...t.skipped, jour}.toList()..sort();
      touch(t);
      return () => remettreLe(t, d);
    }
    final pose = t.pickedOn == jour, limite = t.deadline == jour;
    if (pose) t.pickedOn = null;
    if (limite) t.meta.remove('avant');
    touch(t);
    return () {
      if (pose) t.pickedOn = jour;
      if (limite) t.meta['avant'] = jour;
      touch(t);
    };
  }

  /// Remet une tâche qui revient sur un jour d'où elle avait été retirée.
  void remettreLe(Task t, DateTime d) {
    final l = t.skipped..remove(ymd(d));
    l.isEmpty ? t.meta.remove('sauf') : t.meta['sauf'] = l;
    touch(t);
  }

  /// Une tâche faite un jour passé, notée après coup depuis l'historique : faite ce jour-là, avec
  /// ce qu'elle a compté si elle compte (`n`).
  void addDone(Task t, DateTime day, [int n = 1]) {
    add(t);
    if (t.counts) return setCount(t, n < 1 ? 1 : n, day: day);
    final d = ymd(day);
    t.status = 'done';
    t.doneAt = d == ymd(DateTime.now()) ? nowMs() : _noon(d);
    touch(t);
  }

  /// Faite ou pas pour ce jour-là : une tâche qui revient se coche jour par jour. Si elle
  /// porte des sous-tâches (les vidéos du jour), elle est faite quand elles le sont toutes.
  bool isDone(Task t, [DateTime? day]) {
    if (!t.repeats) return t.status == 'done';
    final d = day ?? DateTime.now();
    return _bySubs(t, d) ? t.subsDoneOn(d) == t.subs.length : t.doneDay(d);
  }

  /// Le jour d'une tâche qui revient se lit-il dans ses sous-tâches ? Oui pour aujourd'hui,
  /// si elle en a : les cases d'un jour passé ne sont pas gardées, seul son compte l'est.
  bool _bySubs(Task t, DateTime d) =>
      t.repeats && t.subs.isNotEmpty && ymd(d) == ymd(DateTime.now());

  /// Les vidéos d'un jour passé, elles, sont gardées une par une : on peut encore les cocher.
  bool _pastSubs(Task t, DateTime d) =>
      t.blankDaily && ymd(d).compareTo(ymd(DateTime.now())) < 0;

  /// Range les cases d'un jour passé, et le compte de ce jour-là avec.
  void _keepDay(Task t, DateTime day, List<Sub> l) {
    t.keepSubs(day, l);
    final d = ymd(day);
    final n = l.where((s) => s.done).length;
    final days = t.doneDays.toList()..remove(d);
    if (n > 0) days.add(d);
    t.meta['faits'] = days;
    if (t.counts) {
      final m = t.counted;
      n > 0 ? m[d] = n : m.remove(d);
      t.meta['nombres'] = m;
    }
    t.status = 'todo';
    touch(t);
  }

  /// Coche ou décoche la vidéo `i` d'un jour passé, depuis l'historique.
  void togglePastSub(Task t, int i, DateTime day) {
    final l = t.subsOn(day);
    if (i >= l.length) return;
    l[i].done = !l[i].done;
    _keepDay(t, day, l);
  }

  /// Un jour passé : les `n` premières vidéos cochées, celles qui le sont déjà d'abord.
  void _tickPast(Task t, DateTime day, int n) {
    final l = t.subsOn(day);
    var left = n.clamp(0, l.length).toInt() - l.where((s) => s.done).length;
    for (final s in left > 0 ? l : l.reversed) {
      if (left == 0) break;
      if (left > 0 && !s.done) {
        s.done = true;
        left--;
      } else if (left < 0 && s.done) {
        s.done = false;
        left++;
      }
    }
    _keepDay(t, day, l);
  }

  /// Ce que disent les sous-tâches du jour : ce qui est coché est compté, et la journée est
  /// tenue dès la première si la tâche compte, quand tout est coché sinon.
  void _daySubs(Task t) {
    final now = DateTime.now();
    final d = ymd(now);
    final n = t.subsDoneOn(now);
    t.avancerIdee(d, t.doneDays.contains(d), t.counts ? n > 0 : n == t.subs.length);
    final days = t.doneDays.toList()..remove(d);
    if (t.counts ? n > 0 : n == t.subs.length) days.add(d);
    t.meta['faits'] = days;
    if (t.counts) {
      final m = t.counted;
      if (n > 0) {
        m[d] = n;
      } else {
        m.remove(d);
      }
      t.meta['nombres'] = m;
    }
    t.meta.remove('doing');
    t.status = 'todo'; // une tâche qui revient n'est jamais close
  }

  /// Coche les `n` premières sous-tâches du jour, et pas les autres. Celles qui le sont déjà
  /// restent cochées d'abord : on ne déplace que ce qu'il faut.
  void _tickSubs(Task t, int n) {
    final now = DateTime.now();
    var left = n.clamp(0, t.subs.length).toInt() - t.subsDoneOn(now);
    for (final s in left > 0 ? t.subs : t.subs.reversed) {
      if (left == 0) break;
      final on = t.subDoneOn(s, now);
      if (left > 0 && !on) {
        s.done = true;
        s.doneAt = nowMs();
        left--;
      } else if (left < 0 && on) {
        s.done = false;
        s.doneAt = null;
        left++;
      }
    }
    _daySubs(t);
  }

  /// Coche ou décoche une tâche pour un jour.
  void toggleDone(Task t, [DateTime? day]) {
    if (!t.repeats) {
      if (t.status == 'done') {
        reopen(t);
      } else {
        complete(t);
      }
      return;
    }
    // Avec des sous-tâches : tout cocher d'un geste, ou tout décocher.
    if (_bySubs(t, day ?? DateTime.now())) {
      _tickSubs(t, isDone(t, day) ? 0 : t.subs.length);
      touch(t);
      return;
    }
    if (_pastSubs(t, day ?? DateTime.now())) {
      _tickPast(t, day!, t.doneDay(day) ? 0 : t.subsOn(day).length);
      return;
    }
    final d = ymd(day ?? DateTime.now());
    final days = t.doneDays.toList();
    t.avancerIdee(d, days.contains(d), !days.contains(d));
    if (days.contains(d)) {
      days.remove(d);
      // Décochée : ce qui avait été compté ce jour-là s'en va avec, et ses points aussi.
      if (t.counted.containsKey(d)) t.meta['nombres'] = t.counted..remove(d);
    } else {
      days.add(d);
    }
    t.meta['faits'] = days;
    t.status = 'todo'; // une tâche qui revient n'est jamais close
    touch(t);
  }

  /// Note combien il en a fait ce jour-là, et coche la journée si le compte n'est pas nul.
  void setCount(Task t, int n, {DateTime? day, String? note}) {
    // Avec des sous-tâches, le compte du jour, ce sont elles : on en coche autant.
    if (_bySubs(t, day ?? DateTime.now())) {
      _tickSubs(t, n);
      touch(t);
      return;
    }
    if (_pastSubs(t, day ?? DateTime.now())) {
      _tickPast(t, day!, n);
      return;
    }
    final d = ymd(day ?? DateTime.now());
    t.avancerIdee(d, t.doneDays.contains(d), n > 0);
    final m = {for (final e in t.counted.entries) e.key: e.value};
    if (n <= 0) {
      m.remove(d);
    } else {
      m[d] = n;
    }
    t.meta['nombres'] = m;
    if (note != null) {
      final j = {for (final e in t.dayNotes.entries) e.key: e.value};
      if (note.trim().isEmpty) {
        j.remove(d);
      } else {
        j[d] = note.trim();
      }
      t.meta['journal'] = j;
    }
    final days = t.doneDays.toList();
    if (n > 0 && !days.contains(d)) days.add(d);
    if (n <= 0) days.remove(d);
    t.meta['faits'] = days;
    if (!t.repeats && t.subs.isEmpty) {
      // Elle ne revient pas : le compte noté, elle est faite et quitte le To do. Remis à
      // zéro, elle y retourne.
      t.status = days.isEmpty ? 'todo' : 'done';
      t.doneAt = days.isEmpty ? null : (d == ymd(DateTime.now()) ? nowMs() : _noon(d));
    } else {
      t.status = 'todo';
    }
    touch(t);
  }

  /// Sur une période : les jours où elle était attendue, ceux qu'il a tenus, et le total
  /// compté. Un jour attendu et passé sans être coché est un jour raté : une tâche qui
  /// revient est éphémère, elle ne se rattrape pas.
  (int due, int held, int counted, int missed) record(Task t, DateTime from, DateTime to) {
    if (!t.repeats) return (0, 0, 0, 0);
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final start = DateTime(from.year, from.month, from.day);
    final born = t.repeatFrom;
    var due = 0, held = 0, counted = 0, missed = 0;
    for (var d = start;
        d.isBefore(to);
        d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.isBefore(DateTime(born.year, born.month, born.day))) continue;
      if (d.isAfter(today)) break;
      if (!t.dueOn(d, kids: kidsOn(d))) continue;
      due++;
      if (t.doneDay(d)) {
        held++;
      } else if (d.isBefore(today)) {
        // La journée en cours n'est pas encore ratée : elle n'est pas finie.
        missed++;
      }
      counted += t.countOn(d);
    }
    return (due, held, counted, missed);
  }

  /// Règle le retour d'une tâche. `mode` vide : elle ne revient plus.
  void setRepeat(Task t, String mode, {List<int>? days, List<String>? dates}) {
    if (mode.isEmpty) {
      t.meta.remove('repete');
      t.meta.remove('jours');
      t.meta.remove('dates');
    } else {
      t.meta['repete'] = mode;
      t.meta['depuis'] = '${t.meta['depuis'] ?? ymd(DateTime.now())}';
      if (days != null) t.meta['jours'] = days;
      if (dates != null) t.meta['dates'] = dates;
      if (mode == 'jours' && t.repeatDays.isEmpty) {
        t.meta['jours'] = [DateTime.now().weekday];
      }
      t.status = 'todo';
    }
    touch(t);
  }

  List<Task> get doneToday {
    final now = DateTime.now();
    return tasks.where((t) => !t.deleted && t.status == 'done' && t.doneOn(now)).toList()
      ..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));
  }

  /// L'historique, de `from` à `to` compris, le plus récent d'abord. Ce qui a été fait : une
  /// tâche simple y entre le jour où elle est terminée ; une tâche qui revient, chaque jour où
  /// elle a été tenue, avec ce qu'il y a compté. Et ce qui ne l'a pas été : les tâches
  /// attendues un jour passé et restées sans coche (`kept` faux), en tête de leur journée avec
  /// ce qui n'est fait qu'en partie (`part` : deux vidéos sur trois). Aujourd'hui n'en compte
  /// pas : la journée n'est pas finie, elles sont dans le To do.
  List<Done> history({DateTime? from, DateTime? to}) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final a = from == null ? '' : ymd(from), z = ymd(to ?? today);
    bool inside(String d) => d.length == 10 && d.compareTo(a) >= 0 && d.compareTo(z) <= 0;
    final out = <Done>[];
    for (final t in tasks) {
      if (t.deleted) continue;
      final c = unitPoints(t);
      if (t.fromPublier) {
        // Une ligne par étape, le jour où elle a été validée dans Publier.
        for (final s in t.subs.where((s) => s.done)) {
          final at = s.doneAt ?? t.updatedAt;
          final d = ymd(DateTime.fromMillisecondsSinceEpoch(at));
          if (inside(d)) out.add(Done(t, d, at, 0, c, step: s.title));
        }
      } else if (t.repeats || t.counts) {
        final m = t.counted;
        final held = {
          for (final d in {if (t.counts) ...m.keys, ...t.doneDays})
            if ((m[d] ?? 1) > 0) d
        };
        for (final d in held.where(inside)) {
          final units = m[d] ?? 1;
          final day = dateOf(d);
          out.add(Done(t, d, _noon(d), t.counts ? units : 0, units * c,
              part: t.blankDaily &&
                  (day == today || t.keptOn(day)) &&
                  units < t.subsOn(day).length));
        }
        if (!t.repeats) continue;
        final born = t.repeatFrom;
        var d = DateTime(born.year, born.month, born.day);
        if (from != null && from.isAfter(d)) d = DateTime(from.year, from.month, from.day);
        for (; d.isBefore(today) && ymd(d).compareTo(z) <= 0; d = DateTime(d.year, d.month, d.day + 1)) {
          final day = ymd(d);
          if (held.contains(day) || !t.dueOn(d, kids: kidsOn(d))) continue;
          out.add(Done(t, day, _noon(day), 0, 0, kept: false));
        }
      } else if (t.status == 'done') {
        final at = t.doneAt ?? t.updatedAt;
        final d = ymd(DateTime.fromMillisecondsSinceEpoch(at));
        if (!inside(d)) continue;
        var units = 0;
        for (final (_, u) in deliveries(t)) {
          units += u;
        }
        out.add(Done(t, d, at, 0, units * c));
      }
    }
    return out
      ..sort((a, b) {
        final r = b.day.compareTo(a.day);
        if (r != 0) return r;
        if (a.whole != b.whole) return a.whole ? 1 : -1;
        final at = b.at.compareTo(a.at);
        return at != 0 ? at : _order(a.task, b.task);
      });
  }

  // ---- Terminées et archives ----

  /// Tâches terminées pas encore archivées, la plus récente d'abord.
  List<Task> get finished =>
      tasks.where((t) => !t.deleted && t.status == 'done' && !t.archived).toList()
        ..sort((a, b) => (b.doneAt ?? 0).compareTo(a.doneAt ?? 0));

  List<Task> get archived =>
      tasks.where((t) => !t.deleted && t.status == 'done' && t.archived).toList()
        ..sort((a, b) => (b.doneAt ?? 0).compareTo(a.doneAt ?? 0));

  /// Le sprint d'une tâche archivée : celui où elle était rangée, sinon la semaine où
  /// elle a été terminée.
  String archiveSprint(Task t) =>
      t.sprint ??
      ymd(Schedule.mondayOf(DateTime.fromMillisecondsSinceEpoch(t.doneAt ?? t.updatedAt)));

  /// Les archives rangées par sprint, le plus récent d'abord.
  Map<String, List<Task>> get archiveBySprint {
    final out = <String, List<Task>>{};
    for (final t in archived) {
      out.putIfAbsent(archiveSprint(t), () => []).add(t);
    }
    return {for (final k in out.keys.toList()..sort((a, b) => b.compareTo(a))) k: out[k]!};
  }

  /// Range toutes les tâches terminées dans les archives.
  void archiveFinished() {
    final now = nowMs();
    for (final t in finished) {
      t.archived = true;
      t.updatedAt = now;
    }
    _changed();
  }

  /// Vide les archives.
  void clearArchive() {
    final now = nowMs();
    for (final t in archived) {
      t.deleted = true;
      t.updatedAt = now;
    }
    _changed();
  }

  /// Tâches faites depuis lundi.
  List<Task> get doneThisWeek {
    final m = Schedule.mondayOf(DateTime.now()).millisecondsSinceEpoch;
    return tasks
        .where((t) => !t.deleted && t.status == 'done' && (t.doneAt ?? 0) >= m)
        .toList()
      ..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));
  }

  /// Tâches ouvertes (hors Parking) jamais touchées depuis 7 jours.
  List<Task> get stale {
    final limit = nowMs() - const Duration(days: 7).inMilliseconds;
    return openTasks.where((t) => !t.parked && t.updatedAt < limit).toList();
  }

  // ---- Tâches ----

  // ---- Score ----

  /// Points d'une tâche faite : la priorité donne la base (P0 = 8 … P4 = 1, comme des
  /// points d'effort agiles), la catégorie la pondère selon son importance.
  static const prioPoints = [8, 5, 3, 2, 1];
  static const catWeight = {
    'Mission': 1.5,
    'Contenu': 1.2,
    'Destiny': 1.2,
    'Personnel': 1.0,
    'Parking': 0.5,
  };
  static double pointsOf(Task t) => prioPoints[t.priority] * (catWeight[t.cat] ?? 1);

  int _scoreBetween(int from, int to) => tasks
      .where((t) =>
          !t.deleted && t.status == 'done' && (t.doneAt ?? 0) >= from && (t.doneAt ?? 0) < to)
      .fold<double>(0, (a, t) => a + pointsOf(t))
      .round();

  /// Points gagnés depuis lundi.
  int get weekScore =>
      _scoreBetween(Schedule.mondayOf(DateTime.now()).millisecondsSinceEpoch, nowMs() + 1);

  /// Points de la semaine précédente, pour comparer.
  int get lastWeekScore {
    final m = Schedule.mondayOf(DateTime.now());
    return _scoreBetween(DateTime(m.year, m.month, m.day - 7).millisecondsSinceEpoch,
        m.millisecondsSinceEpoch);
  }

  /// Note du sprint en cours sur 100 : part des points engagés déjà gagnés.
  /// Finir un P0 de Mission pèse donc bien plus que finir un P4. Nul sans sprint.
  int? get sprintGrade {
    final s = current;
    var done = 0.0, all = 0.0;
    for (final t in tasks) {
      if (t.deleted || t.sprint != s || t.parked) continue;
      all += pointsOf(t);
      if (t.status == 'done') done += pointsOf(t);
    }
    return all == 0 ? null : (100 * done / all).round();
  }

  /// Ce que lit Android, appli fermée : les alertes à l'heure de chaque ligne (alertes.dart), et le widget d'écran
  /// d'accueil, la journée heure par heure des 14 prochains jours (il choisit la sienne, même si l'appli n'a pas été
  /// rouverte), puis le To do.
  Future<void> feedWidget() async {
    if (kIsWeb) return;
    final now = DateTime.now();
    // Le To do, dont le widget ne garde que les priorités choisies dans ses réglages.
    final todo = [
      for (final t in todayTasks()) if (Store.dansTodo(t, DateTime.now()) && t.meta['apercuIdees'] != true) t
    ].take(40).toList();
    final noms = nomsWidget(todo, now, tasks);
    /// L'étape en cours d'une vidéo, ou le compte du jour : « 1/15 », « 2/4 ».
    String compte(Task t, DateTime d) => t.fromPublier && t.nextSub != null
        ? t.nextSub!.title
        : t.counts && (t.countGoal > 0 || t.countOn(d) > 0)
            ? '${t.countOn(d)}${t.countGoal > 0 ? '/${t.countGoal}' : ''}'
            : '';
    final days = <String, dynamic>{};
    final annonces = <Map<String, dynamic>>[];
    for (var i = 0; i < 14; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      final w = schedule.weekOf(d);
      final l = journee(d);
      annonces.addAll(alertesDuJour(l, d, tasks));
      // Une journée entière (Jour de l'an) n'est pas à faire : elle se lit dans l'appli, au-dessus de Today.
      final reste = [for (final x in l) if (!x.faite && !x.entiere) x];
      final courts = nomsWidget([for (final x in reste) ?x.tache], d, tasks).iterator;
      days[ymd(d)] = {
        'week': schedule.nameOf(w),
        'kids': schedule.nameOf(w).toLowerCase().contains('avec'),
        'work': minutesDeTravail(l),
        'fin': ?finDuTravail(l),
        // `end` : une ligne d'agenda passée s'en va ; une tâche ou un rappel reste jusqu'à sa coche.
        'lines': [
          for (final x in reste)
            {
              'h': x.placee ? hm(x.debut!).replaceFirst(' h ', 'h') : '',
              'l': x.tache != null && courts.moveNext() ? courts.current : sansEmoji(x.nom),
              'i': x.sorte == Sorte.rappel ? guessLook(x.nom) ?? 'rappel' : x.sujet,
              if (x.tache == null && x.sorte != Sorte.rappel) 'end': x.fin,
              // L'heure où une tâche devrait être finie (-1 : pas encore placée) : le widget montre d'abord ce qui
              // est en cours et ce qui vient.
              if (x.tache != null) 'f': x.placee ? x.fin : -1,
              if (x.tache != null && compte(x.tache!, d).isNotEmpty) 'n': compte(x.tache!, d),
            }
        ],
      };
    }
    // Android prévient à ces heures-là, appli fermée (Alertes.kt).
    await _prefs.setString('alertes', jsonEncode(annonces));
    await _prefs.setString(
        'widget',
        jsonEncode({
          // Les points de la semaine : un chiffre, sans cible ni rythme.
          'pts': valueWeek,
          'tasks': [
            for (final (i, t) in todo.indexed)
              {
                'p': t.prio,
                't': noms[i],
                'ty': lookOf(t), // son icône, la même que sur sa ligne
                if (compte(t, now).isNotEmpty) 'n': compte(t, now),
              }
          ],
          'days': days,
          // Les médailles, comme en tête de l'ordre du jour. `f` : le dernier jour où elles tiennent à
          // coup sûr, pour que le widget n'affiche pas une série perdue si l'appli reste fermée.
          'series': [
            for (final o in objectifs())
              if (o.rang != null)
                {
                  'r': o.rang!.emoji,
                  'k': o.id,
                  'j': o.jours,
                  'f': serieJusqua(o.serie, DateTime(now.year, now.month, now.day)),
                }
          ],
          // La santé, case par case (0, 1 ou 2 paniers), d'hier et d'aujourd'hui : le widget montre
          // la veille du jour où il s'affiche, même si l'appli n'a pas été rouverte depuis minuit.
          'sante': {
            for (final d in [ymd(DateTime(now.year, now.month, now.day - 1)), ymd(now)])
              d: {for (final k in healthNames.keys) k: healthLevel(d, k)},
          },
        }));
    try {
      await const MethodChannel('bim/widget').invokeMethod('refresh');
    } catch (_) {}
  }

  void _changed() {
    notifyListeners();
    _prefs.setString('doc', Doc(tasks, schedule).encode());
    feedWidget();
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), sync);
  }

  void add(Task t) {
    t.rank = tasks.fold<double>(0, (m, x) => x.rank > m ? x.rank : m) + 1;
    tasks.add(t);
    _changed();
  }

  void touch(Task t) {
    t.updatedAt = nowMs();
    _changed();
  }

  void complete(Task t) {
    if (t.fromPublier) return; // ses étapes se valident dans Publier
    t.avancerIdee(ymd(DateTime.now()), t.status == 'done', true);
    t.doneAt = nowMs();
    t.status = 'done';
    touch(t);
  }

  void reopen(Task t) {
    if (t.fromPublier) return;
    // Une ligne d'agenda cochée n'est une tâche que le temps d'être faite : décochée, elle retourne à l'agenda.
    if (t.meta['agenda'] != null) return remove(t);
    t.avancerIdee(ymd(DateTime.now()), t.status == 'done', false);
    // Les idées comptées en la cochant ne le sont plus.
    final fait = t.doneAt == null ? '' : ymd(DateTime.fromMillisecondsSinceEpoch(t.doneAt!));
    if (!t.counts && t.counted.containsKey(fait)) {
      t.meta['nombres'] = t.counted..remove(fait);
      t.meta['faits'] = t.doneDays.toList()..remove(fait);
    }
    t.archived = false;
    t.doneAt = null;
    t.status = 'todo';
    touch(t);
  }

  // ---- Sous-tâches ----

  // ---- Points de valeur : la valeur livrée, comptée quand la case est cochée ----

  int coefOf(Task t) {
    final k = t.kindOf;
    // Un seul échauffement payé par sprint : le plus ancien.
    if (t.whole &&
        t.sprint != null &&
        tasks.any((o) =>
            !identical(o, t) &&
            !o.deleted &&
            o.sprint == t.sprint &&
            o.kindOf == k &&
            (o.createdAt < t.createdAt || (o.createdAt == t.createdAt && o.id.compareTo(t.id) < 0)))) {
      return 0;
    }
    return schedule.coef[k] ?? 0;
  }
  int plannedOf(Task t) => coefOf(t) * t.unitsTotal;
  int earnedOf(Task t) => coefOf(t) * t.unitsDone;

  static String _pts(int n) => '$n pt${n > 1 ? 's' : ''}';

  /// « 0/9 pts » ou « 2 pts », vide pour une tâche sans points.
  String pointsLabel(Task t) {
    if (t.kindOf.isEmpty) return '';
    return '${earnedOf(t)}/${_pts(plannedOf(t))}';
  }

  /// « 0/3 blocs », vide pour une tâche sans sous-tâche à points.
  String unitsLabel(Task t) {
    final k = kinds[t.kindOf];
    if (k == null || t.subs.isEmpty) return '';
    if (t.kindOf == 'rue') {
      // Bilan des blocs notés : abonnés gagnés et places vendues.
      final noted = t.subs.where((s) => s.data.isNotEmpty);
      final ab = noted.fold(0, (a, s) => a + (s.gained ?? 0));
      final oui = noted.fold(0, (a, s) => a + (s.count('oui') ?? 0));
      return '${t.unitsDone}/${t.unitsTotal} ${k.$2}'
          '${noted.isEmpty ? '' : ' · ${ab >= 0 ? '+' : ''}$ab ab. · $oui place${oui > 1 ? 's' : ''}'}';
    }
    return t.whole
        ? '${t.subsDone}/${t.subs.length} prises${t.best != null ? ' · record ${t.best} s' : ''}'
        : '${t.unitsDone}/${t.unitsTotal} ${k.$2}';
  }

  /// Points d'un groupe de tâches : « 3/13 pts » dès qu'il y en a de gagnés, sinon « 13 pts ».
  String lanePoints(Iterable<Task> ts) {
    final planned = ts.fold(0, (a, t) => a + plannedOf(t));
    final earned = ts.fold(0, (a, t) => a + earnedOf(t));
    return earned > 0 ? '$earned/${_pts(planned)}' : _pts(planned);
  }

  /// « Rue 3/10 blocs · 9/30 pts », vide pour une tâche sans points.
  String valueLabel(Task t) {
    final k = kinds[t.kindOf];
    if (k == null) return '';
    final c = coefOf(t);
    String pts(int n) => '$n pt${n > 1 ? 's' : ''}';
    return t.subs.isEmpty || t.whole
        ? pts(c)
        : '${t.unitsDone}/${t.unitsTotal} ${k.$2} · ${earnedOf(t)}/${pts(plannedOf(t))}';
  }

  // ---- Points : un barème par type de tâche, sans cible ----
  // On compte ce qui a été fait, c'est tout : le but est d'en faire le plus possible chaque
  // semaine, pas d'atteindre un chiffre. Le détail se lit dans le tableau de bord.

  /// Points par unité d'une tâche : ceux réglés sur elle, sinon ceux de son type. Une vidéo de
  /// Publier vaut toujours un point par étape ; installer une appli n'en rapporte aucun.
  int unitPoints(Task t) =>
      t.faceCam || t.fromPublier ? 1 : (t.ownPoints ?? typePointsOf(t)).clamp(0, 99);

  /// Ce que le barème donne à une tâche, sans réglage à elle.
  int typePointsOf(Task t) =>
      lookOf(t) == 'installation' ? 0 : schedule.typePts[t.pointsType] ?? 1;

  static int _noon(String day) =>
      dateOf(day).add(const Duration(hours: 12)).millisecondsSinceEpoch;

  /// Ce qu'une tâche a livré : (instant, nombre d'unités).
  /// - elle compte en cochant : ce qu'il a noté ce jour-là (personnes interrogées, maximes,
  ///   vidéos) ; un jour coché sans compte vaut une unité ;
  /// - elle revient : une unité par jour coché, ou par idée réalisée ce jour-là ;
  /// - elle a des sous-tâches : une unité par sous-tâche cochée ;
  /// - sinon : une unité quand elle est faite, ou une par idée réalisée.
  Iterable<(int, int)> deliveries(Task t) sync* {
    if (t.counts) {
      final n = t.counted;
      for (final d in {...n.keys, ...t.doneDays}) {
        if (d.length != 10) continue;
        final units = n[d] ?? 1;
        if (units > 0) yield (_noon(d), units);
      }
    } else if (t.repeats) {
      final n = t.counted;
      for (final d in t.doneDays) {
        if (d.length == 10) yield (_noon(d), n[d] ?? 1);
      }
    } else if (t.subs.isEmpty) {
      final at = t.doneAt ?? t.updatedAt;
      if (t.status == 'done') {
        yield (at, t.counted[ymd(DateTime.fromMillisecondsSinceEpoch(at))] ?? 1);
      }
    } else {
      var any = false;
      for (final s in t.subs) {
        if (!s.done) continue;
        any = true;
        yield (s.doneAt ?? t.doneAt ?? t.updatedAt, 1);
      }
      // Cochée d'un coup, sans passer par ses sous-tâches : elle compte une fois.
      if (!any && t.status == 'done') yield (t.doneAt ?? t.updatedAt, 1);
    }
  }

  /// Points gagnés entre deux instants, par type de tâche (clés de `pointTypes`).
  Map<String, int> pointsBetween(int from, int to) {
    final out = <String, int>{};
    for (final t in tasks) {
      if (t.deleted) continue;
      final c = unitPoints(t);
      if (c == 0) continue;
      var n = 0;
      for (final (at, units) in deliveries(t)) {
        if (at >= from && at < to) n += units;
      }
      if (n > 0) out[t.pointsType] = (out[t.pointsType] ?? 0) + n * c;
    }
    return out;
  }

  /// Le lundi 0 h de la semaine en cours, et le lundi suivant : la semaine se boucle toute
  /// seule le dimanche à minuit, il n'y a plus rien à clôturer.
  DateTime get weekStart => Schedule.mondayOf(DateTime.now());
  DateTime get weekEnd => weekStart.add(const Duration(days: 7));

  /// L'instant de la toute première chose comptée, null si rien ne l'est encore : avant,
  /// les semaines ne disent rien et ne pèsent pas dans les moyennes.
  int? get firstPointAt {
    int? first;
    for (final t in tasks) {
      if (t.deleted || unitPoints(t) == 0) continue;
      for (final (at, _) in deliveries(t)) {
        if (first == null || at < first) first = at;
      }
    }
    return first;
  }

  /// Points gagnés entre deux instants.
  int valueBetween(int from, int to) =>
      pointsBetween(from, to).values.fold(0, (a, b) => a + b);

  /// Points gagnés cette semaine (lundi → dimanche).
  int get valueWeek =>
      valueBetween(weekStart.millisecondsSinceEpoch, weekEnd.millisecondsSinceEpoch);

  /// Points gagnés un jour donné.
  int valueOn(DateTime d) => valueBetween(
      DateTime(d.year, d.month, d.day).millisecondsSinceEpoch,
      DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch);

  /// Ce que la journée a rapporté.
  int get valueToday => valueOn(DateTime.now());

  bool kidsWeek(String sprint) =>
      schedule.nameOf(schedule.weekOf(dateOf(sprint))).toLowerCase().contains('avec');

  /// Cible d'un sprint : celle corrigée à la main, sinon selon la semaine avec ou sans enfants.
  int targetOf(String sprint) =>
      schedule.targets[sprint] ??
      (kidsWeek(sprint) ? schedule.targetKids : schedule.targetFree);

  /// Points planifiés dans un sprint, tâches faites comprises.
  int plannedIn(String sprint) => tasks
      .where((t) => !t.deleted && t.sprint == sprint)
      .fold(0, (a, t) => a + plannedOf(t));

  int p0In(String sprint) =>
      tasks.where((t) => !t.deleted && t.sprint == sprint && t.priority == 0).length;

  /// Points gagnés dans la rue depuis le début : micro-trottoirs, maximes et drague.
  int get rueTotal {
    final all = pointsBetween(0, 9007199254740991);
    return (all['micro'] ?? 0) + (all['maxime'] ?? 0) + (all['drague'] ?? 0);
  }

  int get bonusEarned => rueTotal ~/ bonusEvery;

  /// Jetons bonus disponibles : un tous les 30 points de rue, moins ceux dépensés.
  int get bonusLeft => (bonusEarned - schedule.spent.length).clamp(0, 9999);

  /// Points de rue déjà gagnés vers le prochain jeton.
  int get bonusProgress => rueTotal % bonusEvery;

  void spendBonus() {
    if (bonusLeft == 0) return;
    schedule.spent.add(nowMs());
    _saveSchedule();
  }

  /// Règle le barème d'un type de tâche.
  void setTypePoints(String type, int v) {
    if (!pointTypes.containsKey(type)) return;
    schedule.typePts[type] = v.clamp(0, 20);
    schedule.typesAt = nowMs();
    _saveSchedule();
  }

  /// Règle les points d'une tâche en particulier ; null : elle reprend ceux de son type.
  void setOwnPoints(Task t, int? v) {
    if (v == null) {
      t.meta.remove('points');
    } else {
      t.meta['points'] = v.clamp(0, 99);
    }
    touch(t);
  }

  /// Toutes cochées : la tâche est faite. Une case décochée : elle redevient à faire.
  void _settle(Task t) {
    if (t.subs.isEmpty) return;
    final all = t.subs.every((s) => s.done);
    t.avancerIdee(ymd(DateTime.now()), t.status == 'done', all);
    if (all && t.status != 'done') {
      t.doneAt = nowMs();
      t.status = 'done';
    } else if (!all && t.status == 'done') {
      t.archived = false;
      t.doneAt = null;
      t.status = 'todo';
    }
  }

  void addSubs(Task t, String title, [int count = 1]) {
    final s = title.trim();
    if (s.isEmpty || count < 1 || t.fromPublier) return;
    for (var i = 1; i <= count; i++) {
      t.subs.add(Sub(count == 1 ? s : '$s ($i/$count)'));
    }
    _settle(t);
    touch(t);
  }

  void toggleSub(Task t, Sub s) {
    if (t.fromPublier) return;
    // Une tâche qui revient : la case vaut pour aujourd'hui, et le compte du jour la suit.
    if (t.repeats) {
      s.done = !t.subDoneOn(s, DateTime.now());
      s.doneAt = s.done ? nowMs() : null;
      _daySubs(t);
      touch(t);
      return;
    }
    s.done = !s.done;
    s.doneAt = s.done ? nowMs() : null;
    t.meta.remove('doing'); // cocher une case reprend la main sur la section
    _settle(t);
    touch(t);
  }

  /// La section d'une tâche : doing (en cours) | todo (à faire) | done (terminé).
  /// `meta['doing']` : section forcée à la main, jusqu'à la prochaine case cochée.
  String sectionOf(Task t) => t.complete
      ? 'done'
      : (t.meta['doing'] == true ||
              (t.meta['doing'] != false && t.subs.any((s) => s.done))
          ? 'doing'
          : 'todo');

  /// Glisser une tâche d'une section à l'autre (En cours / À faire).
  /// `meta['doing']` force la section tant qu'aucune sous-tâche n'est cochée ou décochée.
  /// « Terminé » ne se donne pas à la main : il faut cocher les sous-tâches.
  bool setSection(Task t, String key) {
    if (key == 'done') return false;
    final auto = t.subs.any((s) => s.done);
    if (key == 'doing') {
      auto ? t.meta.remove('doing') : t.meta['doing'] = true;
    } else {
      auto ? t.meta['doing'] = false : t.meta.remove('doing');
    }
    if (t.complete) {
      t.status = 'todo';
      t.doneAt = null;
      t.archived = false;
    }
    touch(t);
    return true;
  }

  void setSubData(Task t, Sub s, Map<String, dynamic> d) {
    s.data = d;
    touch(t);
  }

  void setSubResult(Task t, Sub s, String v) {
    s.result = v.trim();
    touch(t);
  }

  /// Écrit à la main les textes d'une tâche, ou d'une de ses sous-tâches : les temps du
  /// script, le hook, la description, les champs de son type. Un champ vidé s'efface.
  /// `script` : le script posé d'un bloc par une conversation cède la place à ses temps.
  void setTexts(Task t, Sub? s, Map<String, String> values, {bool script = true}) {
    void drop(String k) => s != null ? s.parts.remove(k) : t.meta.remove(k);
    if (script) {
      drop('script');
      if (values.containsKey('conclusion')) drop('camera');
    }
    for (final e in values.entries) {
      final v = e.value.trim();
      if (s != null && e.key == 'Notes') {
        s.note = v; // la carte « Notes » d'une vidéo, c'est son texte long
      } else if (v.isEmpty) {
        drop(e.key);
      } else if (s != null) {
        s.parts[e.key] = v;
      } else {
        t.meta[e.key] = v;
      }
    }
    touch(t);
  }

  void renameSub(Task t, Sub s, String title) {
    final x = title.trim();
    if (x.isEmpty || x == s.title) return;
    s.title = x;
    touch(t);
  }

  void removeSub(Task t, Sub s) {
    t.subs.remove(s);
    _settle(t);
    touch(t);
  }

  void pick(Task t) {
    if (!canPick || t.parked) return;
    t.pickedOn = ymd(DateTime.now());
    touch(t);
  }

  void unpick(Task t) {
    t.pickedOn = null;
    touch(t);
  }

  void park(Task t) {
    t.domain = 'Parking';
    t.sprint = null;
    t.pickedOn = null;
    t.call = false;
    touch(t);
  }

  /// Copie une tâche, rangée juste après l'originale : même contenu, à refaire.
  /// Les résultats ne sont pas repris (cases décochées, pas de date de fin, pas de report).
  Task duplicate(Task t) {
    final c = Task.fromJson({...t.toJson(), 'id': newId()})
      ..title = '${t.title} (copie)'
      ..status = 'todo'
      ..doneAt = null
      ..pickedOn = null
      ..archived = false
      ..deleted = false
      ..result = ''
      ..createdAt = nowMs()
      ..updatedAt = nowMs()
      ..subs = [for (final s in t.subs) Sub(s.title, note: s.note, parts: {...s.parts})]
      ..rank = t.rank + .5;
    c.meta.remove('reports');
    c.meta.remove('reporteDe');
    c.meta.remove('passe'); // l'historique reste à l'originale
    tasks.add(c);
    _changed();
    return c;
  }

  void remove(Task t) {
    t.deleted = true;
    touch(t);
  }

  void putBack(Task t) {
    t.deleted = false;
    touch(t);
  }

  // ---- Blocs ----

  void _saveSchedule() {
    schedule.updatedAt = nowMs();
    _changed();
  }

  /// « J'y suis » : enregistre l'heure de l'appui.
  void check(Occ o) {
    schedule.checks[o.key] = nowMs();
    _saveSchedule();
  }

  // ---- Rappels ----

  /// Dans Maintenant : les rappels du jour et ceux d'avant, tant qu'ils ne sont pas cochés.
  /// Une fois coché, un rappel disparaît d'ici ; il reste visible dans l'agenda.
  List<Map<String, dynamic>> get remindersNow {
    final d = ymd(DateTime.now());
    return schedule.events
        .where((e) =>
            e['rappel'] == true &&
            e['deleted'] != true &&
            e['done'] != true &&
            '${e['date']}'.isNotEmpty &&
            '${e['date']}'.compareTo(d) <= 0)
        .toList()
      ..sort((a, b) => '${a['date']}${'${a['start']}'.padLeft(4, '0')}'
          .compareTo('${b['date']}${'${b['start']}'.padLeft(4, '0')}'));
  }

  /// Dans l'agenda du jour : les rappels restés ouverts des jours d'avant, puis ceux
  /// d'aujourd'hui, cochés ou non. Un rappel n'arrive que le jour dit.
  List<Map<String, dynamic>> get remindersToday {
    final d = ymd(DateTime.now());
    return schedule.events
        .where((e) =>
            e['rappel'] == true &&
            e['sante'] == null &&
            e['deleted'] != true &&
            '${e['date']}'.isNotEmpty &&
            ('${e['date']}' == d || (e['done'] != true && '${e['date']}'.compareTo(d) < 0)))
        .toList()
      ..sort((a, b) => '${a['date']}${'${a['start']}'.padLeft(4, '0')}'
          .compareTo('${b['date']}${'${b['start']}'.padLeft(4, '0')}'));
  }

  /// Crée un rappel, ou corrige celui donné. `repeat` : vide (une fois), 'semaine' ou 'mois'.
  /// Chaque semaine : `days`, les jours choisis (1 = lundi … 7 = dimanche). Chaque mois :
  /// `dom`, le jour du mois. `genre` : enfant, admin, medical, travail ou perso. Un réglage
  /// laissé à null reste tel qu'il est. La date est celle du premier passage : si le jour
  /// donné n'en est pas un, le rappel part au suivant. Un rappel qui revient se repose tout
  /// seul à son passage suivant quand on le coche.
  Map<String, dynamic> saveReminder(Map<String, dynamic>? e, String label, DateTime day, int start,
      {String repeat = '', String? genre, List<int>? days, int? dom, String? tel}) {
    if (e == null) {
      e = {'id': newId(), 'blockId': null, 'cutEnd': null, 'rappel': true, 'done': false};
      schedule.events.add(e);
    }
    e['label'] = label.trim();
    e['start'] = start;
    if (repeat.isEmpty) {
      e.remove('repeat');
    } else {
      e['repeat'] = repeat;
    }
    if (repeat != 'semaine') {
      e.remove('days');
    } else if (days != null) {
      if (days.isEmpty) {
        e.remove('days');
      } else {
        e['days'] = days.toSet().toList()..sort();
      }
    }
    if (repeat != 'mois') {
      e.remove('dom');
    } else if (dom != null) {
      if (dom >= 1 && dom <= 31) {
        e['dom'] = dom;
      } else {
        e.remove('dom');
      }
    }
    e['date'] = ymd(firstDate(day, repeat, days: reminderDays(e), dom: reminderDom(e)));
    if (genre != null) {
      if (genre.isEmpty || genre == 'perso') {
        e.remove('genre');
      } else {
        e['genre'] = genre;
      }
    }
    // Le numéro d'un rappel d'appel, à composer d'un appui.
    if (tel != null) {
      if (tel.trim().isEmpty) {
        e.remove('tel');
      } else {
        e['tel'] = tel.trim();
      }
    }
    e['at'] = nowMs();
    _saveSchedule();
    return e;
  }

  /// Le premier jour où tombe un rappel qui revient, à partir de `from` compris.
  static DateTime firstDate(DateTime from, String repeat,
      {List<int> days = const [], int dom = 0}) {
    final f = DateTime(from.year, from.month, from.day);
    if (repeat == 'semaine' && days.isNotEmpty) {
      for (var i = 0; i < 7; i++) {
        final n = DateTime(f.year, f.month, f.day + i);
        if (days.contains(n.weekday)) return n;
      }
    }
    if (repeat == 'mois' && dom > 0) {
      final here = domIn(f.year, f.month, dom);
      return here.isBefore(f) ? domIn(f.year, f.month + 1, dom) : here;
    }
    return f;
  }

  /// La date suivante d'un rappel qui revient. Chaque semaine : le prochain des jours
  /// choisis, sinon sept jours plus tard. Chaque mois : le jour dit, ramené au dernier jour
  /// du mois quand il est plus court.
  static DateTime nextDate(DateTime d, String repeat, {List<int> days = const [], int dom = 0}) {
    switch (repeat) {
      case 'semaine':
        for (var i = 1; i <= 7 && days.isNotEmpty; i++) {
          final n = DateTime(d.year, d.month, d.day + i);
          if (days.contains(n.weekday)) return n;
        }
        return DateTime(d.year, d.month, d.day + 7);
      case 'mois':
        return domIn(d.year, d.month + 1, dom > 0 ? dom : d.day);
      case 'an':
        return DateTime(d.year + 1, d.month, d.day);
    }
    return d;
  }

  /// Le passage suivant d'un rappel qui revient, sans ceux qui sont déjà derrière nous.
  static String nextPass(Map<String, dynamic> e) {
    final repeat = '${e['repeat']}', days = reminderDays(e), dom = reminderDom(e);
    final today = ymd(DateTime.now());
    var n = nextDate(dateOf('${e['date']}'), repeat, days: days, dom: dom);
    for (var i = 0; i < 400 && ymd(n).compareTo(today) < 0; i++) {
      n = nextDate(n, repeat, days: days, dom: dom);
    }
    return ymd(n);
  }

  /// Un rappel coché disparaît ; s'il revient, il repart à son passage suivant.
  void toggleReminder(Map<String, dynamic> e) {
    if ('${e['repeat'] ?? ''}'.isNotEmpty && e['done'] != true && '${e['date'] ?? ''}'.isNotEmpty) {
      e['date'] = nextPass(e);
      e['done'] = false;
      e['lastDone'] = nowMs();
    } else {
      e['done'] = e['done'] != true;
    }
    e['at'] = nowMs();
    _saveSchedule();
  }

  /// Annule une coche ou une suppression : le rappel redevient ce qu'il était.
  void remettreRappel(Map<String, dynamic> avant) {
    schedule.events.removeWhere((e) => e['id'] == avant['id']);
    schedule.events.add({...avant, 'at': nowMs()});
    _saveSchedule();
  }

  /// Supprimé : gardé sans date un mois, pour que la suppression gagne sur les autres appareils.
  void removeReminder(Map<String, dynamic> e) {
    e['deleted'] = true;
    e['date'] = '';
    e['at'] = nowMs();
    _saveSchedule();
  }

  // ---- Santé du jour : deux cases par date, à part des points du sprint ----
  // Une fiche par date, rangée avec les rappels pour suivre la même synchro : sans date
  // d'agenda, elle ne s'affiche nulle part ailleurs. `p` (physique) et `m` (mentale) valent
  // true (tenu), false (pas tenu) ou null (pas renseigné).

  Map<String, dynamic>? _healthOf(String day) =>
      schedule.events.where((e) => e['sante'] == day && e['deleted'] != true).firstOrNull;

  /// Tenu ou pas : true dès le premier niveau.
  bool? health(String day, String k) => _healthOf(day)?[k] as bool?;

  /// Le niveau d'une case : 0 (rien), 1 (un panier) ou 2 (deux paniers). Le second est noté à
  /// part, `p2`, `m2`… : une version plus ancienne de l'appli y lit toujours « tenu », sans buter.
  int healthLevel(String day, String k) {
    final e = _healthOf(day);
    if (e?[k] != true) return 0;
    return e?['${k}2'] == true ? 2 : 1;
  }

  /// Un appui : un panier. Un deuxième : deux paniers. Un troisième efface la case.
  void cycleHealth(String day, String k) {
    var e = _healthOf(day);
    if (e == null) {
      e = {
        'id': 'sante-$day', 'date': '', 'start': 0, 'label': '', 'blockId': null,
        'cutEnd': null, 'rappel': true, 'done': true, 'sante': day,
      };
      schedule.events.add(e);
    }
    switch (healthLevel(day, k)) {
      case 0:
        e[k] = true;
        e.remove('${k}2');
      case 1:
        e['${k}2'] = true;
      default:
        e[k] = null;
        e.remove('${k}2');
    }
    e['at'] = nowMs();
    _saveSchedule();
  }

  /// Paniers santé de la semaine du sprint, par colonne : 7 jours à 2 paniers, 14 au plus.
  Map<String, int> healthIn(String sprint) {
    final d0 = dateOf(sprint);
    final out = {for (final k in healthNames.keys) k: 0};
    for (var i = 0; i < 7; i++) {
      final d = ymd(DateTime(d0.year, d0.month, d0.day + i));
      for (final k in healthNames.keys) {
        out[k] = out[k]! + healthLevel(d, k);
      }
    }
    return out;
  }

  /// Total des paniers santé de la semaine du sprint.
  int healthTotal(String sprint) => healthIn(sprint).values.fold(0, (a, b) => a + b);

  /// Heure de fin choisie pour le bloc raccourci par une date ponctuelle.
  void setCut(Map<String, dynamic> event, int minutes) {
    event['cutEnd'] = minutes;
    _saveSchedule();
  }

  /// Crée un bloc fixe (ou un repère), ou corrige celui donné : nom, heures, jours, semaines.
  Block saveBlock(Block? b,
      {required String label,
      required int start,
      required int end,
      required List<int> days,
      required String week}) {
    if (b == null) {
      b = Block(id: newId());
      schedule.blocks.add(b);
    }
    b
      ..label = label.trim()
      ..start = start
      ..end = b.fixed ? end : start
      ..days = (days.toSet().toList()..sort())
      ..week = week;
    _touchBlocks();
    return b;
  }

  /// Supprime des blocs pour de bon, tous leurs jours avec.
  void removeBlocks(Iterable<String> ids) {
    final gone = ids.toSet();
    schedule.blocks.removeWhere((b) => gone.contains(b.id));
    schedule.moves.removeWhere((m) => gone.contains('${m['key']}'.split('|').first));
    _touchBlocks();
  }

  /// Retire un bloc ce jour-là seulement : les autres jours, il reste.
  void skipDay(Occ o) {
    schedule.moves.removeWhere((m) => m['key'] == o.key);
    schedule.moves.add({'key': o.key, 'toDate': '', 'toStart': 0, 'at': nowMs()});
    _touchBlocks();
  }

  /// Annule une suppression : les blocs reviennent tels qu'ils étaient.
  void restoreBlocks(List<Block> blocks) {
    final have = schedule.blocks.map((b) => b.id).toSet();
    schedule.blocks.addAll(blocks.where((b) => !have.contains(b.id)));
    _touchBlocks();
  }

  /// Annule un retrait d'un jour : le bloc revient ce jour-là, à sa place. On ne retire pas la
  /// ligne (la fusion réunit les déplacements, le retrait reviendrait du dépôt) : on la remplace.
  void unskipDay(Occ o) {
    schedule.moves.removeWhere((m) => m['key'] == o.key);
    schedule.moves.add({'key': o.key, 'toDate': o.date, 'toStart': o.start, 'duree': o.end - o.start, 'at': nowMs()});
    _touchBlocks();
  }

  /// Les blocs qui portent le même nom (« Rue » : un par semaine et par horaire).
  List<Block> blocksNamed(String label) => schedule.blocks
      .where((b) => b.label.trim().toLowerCase() == label.trim().toLowerCase())
      .toList();

  void _touchBlocks() {
    schedule.blocksAt = nowMs();
    _saveSchedule();
  }

  /// Déplace un bloc dans la même semaine (entretien de mission à son heure).
  /// Met un bloc ailleurs, cette fois-là : `duree` absente, il garde celle de son créneau.
  void move(Occ o, String toDate, int toStart, {int? duree}) {
    schedule.moves.removeWhere((m) => m['key'] == o.key);
    schedule.moves.add({'key': o.key, 'toDate': toDate, 'toStart': toStart, 'duree': ?duree, 'at': nowMs()});
    _saveSchedule();
  }

  void reviewed() {
    schedule.reviewedOn = ymd(DateTime.now());
    _saveSchedule();
  }

  /// Est-il en train d'écrire dans un champ ?
  bool get _typing {
    try {
      final c = FocusManager.instance.primaryFocus?.context;
      return c != null &&
          (c.widget is EditableText || c.findAncestorWidgetOfExactType<EditableText>() != null);
    } catch (_) {
      return false; // pas d'écran (les tests)
    }
  }

  /// Passe les tâches au jour d'aujourd'hui : la veille est rangée, les vidéos repartent à
  /// blanc (jours.dart). Avant la synchro, sans toucher à leur date : ce qu'un autre appareil
  /// a fait hier soir l'emporte encore. Une fois la synchro faite (`synced`), le passage est
  /// daté de minuit : il gagne sur la veille, et perd contre tout ce qui a été fait depuis.
  void _newDay({bool synced = false}) {
    if (_typing) return; // on attend qu'il ait fini : son texte reste à sa journée
    final now = DateTime.now();
    final today = ymd(now);
    final midnight = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    var moved = false;
    for (final t in tasks) {
      if (t.rollTo(now)) moved = true;
      if (synced && !t.deleted && t.lot == today && t.updatedAt < midnight) {
        t.updatedAt = midnight;
        moved = true;
      }
    }
    if (!moved || _lecture) return;
    _prefs.setString('doc', Doc(tasks, schedule).encode());
    feedWidget();
  }

  void _purge() {
    final old = nowMs() - const Duration(days: 60).inMilliseconds;
    // Une vidéo retirée garde sa trace : Publier la croirait nouvelle, et elle reviendrait.
    tasks.removeWhere((t) => t.deleted && t.updatedAt < old && !t.fromPublier);
  }

  /// Télécharge un fichier privé du dépôt de données (vidéo ou image jointe à une tâche).
  Future<Uint8List> media(String path) async {
    if (!linked) throw 'Relie Bim à GitHub (icône nuage) pour voir ce fichier';
    final r = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/contents/${Uri.encodeFull(path)}'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/vnd.github.raw',
          'X-GitHub-Api-Version': '2022-11-28',
        });
    if (r.statusCode != 200) throw 'Fichier introuvable (${r.statusCode})';
    return r.bodyBytes;
  }

  // ---- Synchro GitHub (fichier backlog.json d'un dépôt privé) ----

  void _merge(Doc remote) {
    final byId = {for (final t in tasks) t.id: t};
    for (final r in remote.tasks) {
      final l = byId[r.id];
      if (l == null) {
        tasks.add(r);
      } else if (r.updatedAt > l.updatedAt) {
        tasks[tasks.indexOf(l)] = r..keepVideo(l);
      } else if (r.updatedAt == l.updatedAt &&
          r.lot.isNotEmpty &&
          r.lot == l.lot &&
          jsonEncode(r.toJson()) != jsonEncode(l.toJson())) {
        // Deux appareils ont passé le jour chacun de leur côté : on garde la version du dépôt,
        // pour ne pas se la renvoyer sans fin.
        l.subs = r.subs;
        l.meta = r.meta;
      } else {
        l.keepVideo(r);
      }
    }
    _mergeSchedule(remote.schedule);
  }

  @visibleForTesting
  void mergeSchedule(Schedule r) => _mergeSchedule(r);

  /// Fusionne l'agenda sans jamais rien perdre : un agenda local vide ne peut pas
  /// effacer les blocs du dépôt, et les appuis « J'y suis », déplacements, sprints
  /// et heures de fin des deux côtés sont réunis.
  void _mergeSchedule(Schedule r) {
    final l = schedule;
    final remoteNewer = r.updatedAt > l.updatedAt;
    final newer = remoteNewer ? r : l;
    final older = remoteNewer ? l : r;
    // Réglages (blocs, dates, alternance) : le côté le plus récent qui a des blocs.
    final cfg = newer.blocks.isNotEmpty ? newer : (older.blocks.isNotEmpty ? older : newer);
    final other = identical(cfg, l) ? r : l;
    // Blocs touchés à la main : le côté qui les a modifiés en dernier, même vidés.
    final blk = l.blocksAt == r.blocksAt ? cfg : (l.blocksAt > r.blocksAt ? l : r);
    // Rappels : réunis des deux côtés ; pour un même rappel, la modification la plus récente.
    final raps = <String, Map<String, dynamic>>{};
    for (final e in [...l.events, ...r.events].where((e) => e['rappel'] == true)) {
      final o = raps['${e['id']}'];
      if (o == null || ((e['at'] ?? 0) as num) > ((o['at'] ?? 0) as num)) raps['${e['id']}'] = e;
    }
    final old = nowMs() - 30 * 86400000;
    raps.removeWhere((_, e) => e['deleted'] == true && ((e['at'] ?? 0) as num) < old);
    final events = [
      ...(raps.values.toList()..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'))),
      for (final e in cfg.events.where((e) => e['rappel'] != true))
        {
          ..._derniere(e, other.events),
          'cutEnd': newer.events.where((x) => x['id'] == e['id']).firstOrNull?['cutEnd'] ??
              older.events.where((x) => x['id'] == e['id']).firstOrNull?['cutEnd'] ??
              e['cutEnd'],
        }
    ];
    // Déplacements : réunis ; pour un même bloc un même jour, le dernier fait.
    final moves = <String, Map<String, dynamic>>{for (final m in older.moves) '${m['key']}': m};
    for (final m in newer.moves) {
      final o = moves['${m['key']}'];
      if (o == null || ((m['at'] ?? 0) as num) >= ((o['at'] ?? 0) as num)) moves['${m['key']}'] = m;
    }
    final checks = <String, int>{...other.checks};
    cfg.checks.forEach((k, v) => checks[k] = checks.containsKey(k) && checks[k]! < v ? checks[k]! : v);
    // Réglages des points : le côté le plus récent qui les connaît.
    final pts = newer.hasPoints ? newer : (older.hasPoints ? older : newer);
    // Le barème par type : le côté qui l'a réglé en dernier.
    final bar = l.typesAt >= r.typesAt ? l : r;
    final reviews = [l.reviewedOn, r.reviewedOn].whereType<String>().toList()..sort();
    schedule = Schedule(
      updatedAt: newer.updatedAt,
      anchor: cfg.anchor,
      nameA: cfg.nameA,
      nameB: cfg.nameB,
      blocks: blk.blocks,
      blocksAt: blk.blocksAt,
      events: events,
      moves: moves.values.toList(),
      checks: checks,
      reviewedOn: reviews.isEmpty ? null : reviews.last,
      since: cfg.since,
      sprints: {...l.sprints, ...r.sprints}.toList()..sort(),
      coef: pts.coef,
      types: bar.typePts,
      typesAt: bar.typesAt,
      targets: {...(identical(pts, l) ? r : l).targets, ...pts.targets},
      targetKids: pts.targetKids,
      targetFree: pts.targetFree,
      spent: {...l.spent, ...r.spent}.toList()..sort(), // une dépense n'est jamais perdue
      // Clôtures : réunies ; pour un même sprint, la décision la plus récente l'emporte.
      closures: {
        ...l.closures,
        for (final e in r.closures.entries)
          if (((e.value['at'] ?? 0) as num) >= ((l.closures[e.key]?['at'] ?? 0) as num))
            e.key: e.value,
      },
    );
  }

  /// Une date déplacée des deux côtés garde la dernière heure qu'on lui a donnée.
  static Map<String, dynamic> _derniere(Map<String, dynamic> e, List<Map<String, dynamic>> autres) {
    final o = autres.where((x) => x['id'] == e['id'] && x['rappel'] != true).firstOrNull;
    return o != null && ((o['at'] ?? 0) as num) > ((e['at'] ?? 0) as num) ? o : e;
  }

  String get _adresse => 'https://api.github.com/repos/$repo/contents/backlog.json';
  Map<String, String> get _entetes => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  /// Les données du dépôt et leur version ; rien s'il n'y en a pas encore.
  Future<(String?, String?)> _telecharger() async {
    final r = await http
        .get(Uri.parse('$_adresse?t=${nowMs()}'), headers: _entetes)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      return (
        j['sha'] as String,
        utf8.decode(base64.decode((j['content'] as String).replaceAll('\n', '')))
      );
    }
    if (r.statusCode == 401) throw 'GitHub ne reconnaît pas ce jeton : il est mal copié ou expiré.';
    if (r.statusCode != 404) throw 'GitHub a répondu ${r.statusCode}';
    // Fichier absent (premier lancement) ou dépôt invisible pour ce jeton ?
    final depot = await http
        .get(Uri.parse('https://api.github.com/repos/$repo'), headers: _entetes)
        .timeout(const Duration(seconds: 20));
    if (depot.statusCode != 200) {
      throw 'Ce jeton ne voit pas le dépôt $repo. Sur GitHub, modifie le jeton : '
          '« Only select repositories » → bim-data, puis Contents → « Read and write ».';
    }
    return (null, null);
  }

  Future<void> sync() async {
    if (!linked || _syncing || _lecture) return;
    _syncing = true;
    syncState = 'sync';
    notifyListeners();
    try {
      for (var i = 0; i < 3; i++) {
        final (sha, text) = await _telecharger();
        String? theirs;
        if (text != null) {
          final remote = Doc.fromJson(jsonDecode(text) as Map<String, dynamic>);
          theirs = remote.encode();
          _merge(remote);
          _newDay(synced: true);
          _prefs.setString('doc', Doc(tasks, schedule).encode());
        }
        final mine = Doc(tasks, schedule).encode();
        if (mine == theirs) break;
        final p = await http.put(Uri.parse(_adresse),
            headers: _entetes,
            body: jsonEncode({
              'message': 'bim : synchro',
              'content': base64.encode(utf8.encode(mine)),
              'sha': ?sha,
            })).timeout(const Duration(seconds: 20));
        if (p.statusCode == 200 || p.statusCode == 201) break;
        if (p.statusCode == 403 || p.statusCode == 404) {
          throw 'Ce jeton peut lire $repo mais pas y écrire. Sur GitHub, modifie le jeton : '
              'Contents → « Read and write ».';
        }
        if (p.statusCode != 409 && p.statusCode != 422) {
          throw 'GitHub a refusé l\'écriture (${p.statusCode})';
        }
        if (i == 2) throw 'Conflit de synchro, réessaie';
      }
      feedWidget();
      syncState = 'ok';
      syncError = '';
      lastSync = nowMs();
    } on TimeoutException {
      syncState = 'error';
      syncError = 'GitHub ne répond pas. Vérifie la connexion, puis réessaie.';
    } catch (e) {
      syncState = 'error';
      syncError = '$e';
    }
    _syncing = false;
    notifyListeners();
  }
}

/// Une ligne de l'historique : une tâche et ce qu'elle est devenue un jour donné.
class Done {
  final Task task;
  final String day; // aaaa-mm-jj
  final int at; // l'instant, pour ranger la journée
  final int count; // ce qui a été compté ce jour-là, 0 si la tâche ne compte pas
  final int points;
  final bool kept; // faux : attendue ce jour-là, et restée sans coche
  final bool part; // faite en partie : des vidéos restent sans coche
  final String step; // l'étape validée, pour une vidéo de Publier
  const Done(this.task, this.day, this.at, this.count, this.points,
      {this.kept = true, this.part = false, this.step = ''});
  bool get whole => kept && !part;
}
