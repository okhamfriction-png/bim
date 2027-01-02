import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'alertes.dart';
import 'mise_a_jour.dart';
import 'google.dart';
import 'idees.dart';
import 'liaison.dart';
import 'media_io.dart' if (dart.library.js_interop) 'media_web.dart';
import 'defi.dart';
import 'heures.dart' show aPlacer;
import 'models.dart';
import 'notes.dart';
import 'store.dart';
import 'tout.dart';
import 'types.dart';

/// Palette claire et sombre.
class Pal {
  final Color bg, card, ink, sub, line, accent, onAccent, soft;
  const Pal(this.bg, this.card, this.ink, this.sub, this.line, this.accent, this.onAccent,
      this.soft);

  static const light = Pal(Color(0xFFF2F3F6), Color(0xFFFFFFFF), Color(0xFF14161B),
      Color(0xFF667085), Color(0xFFDFE2E8), Color(0xFFFFB000), Color(0xFF1C1917),
      Color(0xFFF7F8FA));
  static const dark = Pal(Color(0xFF0D0F13), Color(0xFF171A20), Color(0xFFF2F3F5),
      Color(0xFF9AA1AE), Color(0xFF2B303A), Color(0xFFFFB627), Color(0xFF1C1917),
      Color(0xFF1E222A));

  static Pal of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? dark : light;
}

const prioColors = [
  Color(0xFFEF4444),
  Color(0xFFF97316),
  Color(0xFF3B82F6),
  Color(0xFF64748B),
];
const prioNames = ['P0', 'P1', 'P2', 'P3'];

const domains = <String, Color>{
  'Mission': Color(0xFF3B82F6),
  'Contenu': Color(0xFFF59E0B),
  'Destiny': Color(0xFFA855F7),
  'Personnel': Color(0xFF22C55E),
  'Parking': Color(0xFF94A3B8),
};

const domainIcons = <String, IconData>{
  'Mission': Icons.work_rounded,
  'Contenu': Icons.play_circle_rounded,
  'Destiny': Icons.theater_comedy_rounded,
  'Personnel': Icons.person_rounded,
  'Parking': Icons.local_parking_rounded,
};

IconData iconOf(String d) => domainIcons[d] ?? Icons.label_rounded;

Color domainOf(String d) => domains[d] ?? const Color(0xFF94A3B8);

const dayLetters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const dayNames = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const monthNames = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
  'septembre', 'octobre', 'novembre', 'décembre'
];

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Ce qu'une liste laisse libre en bas, pour que sa fin passe au-dessus des icônes qui flottent.
const dockSpace = 104.0;
String longDate(DateTime d) =>
    '${cap(dayNames[d.weekday - 1])} ${d.day} ${monthNames[d.month - 1]}';
String hm(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
}

String dur(int minutes) {
  if (minutes < 60) return '$minutes min';
  final m = minutes % 60;
  return m == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h ${m.toString().padLeft(2, '0')}';
}

/// Le nom d'une ligne de la journée et, à côté, le temps qu'elle prend, en italique. Un nom long se coupe, pas la durée.
class NomEtDuree extends StatelessWidget {
  final Widget nom;
  final int duree; // en minutes ; 0 : rien à dire
  const NomEtDuree(this.nom, this.duree, {super.key});
  @override
  Widget build(BuildContext context) {
    if (duree <= 0) return nom;
    return Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      Flexible(child: nom),
      const SizedBox(width: 7),
      Text(dur(duree),
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
              fontSize: 12.5,
              height: 1.25,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w500,
              color: Pal.of(context).sub)),
    ]);
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, this.color, {this.icon, super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null)
            Padding(
                padding: const EdgeInsets.only(right: 5),
                child: Icon(icon, size: 15, color: Color.lerp(color, Pal.of(context).ink, .35))),
          Text(text,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color.lerp(color, Pal.of(context).ink, .35))),
        ]),
      );
}

/// Une boîte fermée : un en-tête, puis des lignes séparées par un filet.
class Panel extends StatelessWidget {
  final Widget? header;
  final List<Widget> children;
  final Color? accent;
  final EdgeInsetsGeometry margin;
  final bool fill; // la dernière ligne prend toute la hauteur restante
  const Panel(
      {this.header,
      this.fill = false,
      required this.children,
      this.accent,
      this.margin = const EdgeInsets.fromLTRB(16, 6, 16, 6),
      super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent ?? p.line, width: accent != null ? 1.5 : 1),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                    color: const Color(0xFF101828).withValues(alpha: .05),
                    blurRadius: 10,
                    offset: const Offset(0, 2))
              ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (header != null)
          Container(
            color: accent != null ? Color.alphaBlend(accent!.withValues(alpha: .14), p.card) : p.soft,
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: header,
          ),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0 || header != null) Container(height: 1, color: p.line),
          if (fill && i == children.length - 1) Expanded(child: children[i]) else children[i],
        ],
      ]),
    );
  }
}

/// En-tête de boîte : icône, titre, sous-titre, compteur, action à droite.
class PanelHead extends StatelessWidget {
  final IconData? icon;
  final Color? color;
  final String title;
  final String? subtitle;
  final String? count;
  final Widget? trailing;
  const PanelHead(this.title,
      {this.icon, this.color, this.subtitle, this.count, this.trailing, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(children: [
      if (icon != null)
        Container(
          width: 30,
          height: 30,
          margin: const EdgeInsets.only(right: 10),
          decoration: BoxDecoration(
              color: (color ?? p.sub).withValues(alpha: .16),
              borderRadius: BorderRadius.circular(9)),
          child: Icon(icon, size: 17, color: color ?? p.sub),
        ),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
          if (subtitle != null)
            Text(subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.sub)),
        ]),
      ),
      if (count != null) ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .48),
        child: FittedBox(fit: BoxFit.scaleDown, child: Counter(count!)),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Petit compteur gris.
class Counter extends StatelessWidget {
  final String text;
  const Counter(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      margin: const EdgeInsets.only(left: 8, right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(99)),
      child: Text(text,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
    );
  }
}

/// Des priorités, dites dans l'ordre : « P0 », « P1 et P2 », « P0, P1 et P3 ».
String prioList(Set<int> prios) {
  final l = [for (final i in prios.toList()..sort()) prioNames[i]];
  return l.length < 2 ? l.join() : '${l.take(l.length - 1).join(', ')} et ${l.last}';
}

/// Étiquette de priorité P0 à P3.
class PrioChip extends StatelessWidget {
  final int priority;
  const PrioChip(this.priority, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = prioColors[priority];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
          color: c.withValues(alpha: priority == 0 ? 1 : .18),
          borderRadius: BorderRadius.circular(6)),
      child: Text(prioNames[priority],
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: priority == 0 ? Colors.white : Color.lerp(c, Pal.of(context).ink, .45))),
    );
  }
}

/// Connecté ou pas : l'icône du réseau en vert, ou une croix rouge. Rien à lire.
class SyncSign extends StatelessWidget {
  final double size;
  const SyncSign({this.size = 22, super.key});
  @override
  Widget build(BuildContext context) => store.connected
      ? Icon(Icons.wifi_rounded,
          size: size, color: const Color(0xFF22C55E), semanticLabel: 'Connecté')
      : Icon(Icons.close_rounded,
          size: size, color: const Color(0xFFEF4444), semanticLabel: 'Pas connecté');
}

/// Un message court en bas de l'écran, avec de quoi revenir en arrière. Il s'en va tout seul :
/// sans `persist: false`, Flutter garderait à l'écran un message qui porte un bouton.
void sayUndo(ScaffoldMessengerState says, String text, VoidCallback undo) => says
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    duration: const Duration(seconds: 4),
    persist: false,
    content: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
    action: SnackBarAction(label: 'Annuler', onPressed: undo),
  ));

/// Choisir une priorité, de P0 à P3, côte à côte.
class PrioPicks extends StatelessWidget {
  final int prio;
  final ValueChanged<int> onChanged;
  final bool tight; // dans une tâche ouverte : la place d'à côté va à ses icônes
  const PrioPicks(this.prio, this.onChanged, {this.tight = false, super.key});
  @override
  Widget build(BuildContext context) => Wrap(spacing: tight ? 6 : 8, runSpacing: 8, children: [
        for (var i = 0; i < prioNames.length; i++)
          Pick(prioNames[i], prio == i, () => onChanged(i), color: prioColors[i], side: tight ? 10 : 14),
      ]);
}

/// Titre de section au-dessus des boîtes.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {this.trailing, super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 16, 4),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12.5,
                    letterSpacing: .8,
                    fontWeight: FontWeight.w800,
                    color: Pal.of(context).sub)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Sélecteur à segments, dans un seul cadre.
class Segmented extends StatelessWidget {
  final Map<String, String> items;
  final String value;
  final ValueChanged<String> onChanged;
  final bool expand;
  const Segmented(this.items, this.value, this.onChanged, {this.expand = false, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget seg(MapEntry<String, String> e) {
      final on = e.key == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(e.key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: expand ? 6 : 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? p.card : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: on
                ? [BoxShadow(color: Colors.black.withValues(alpha: .10), blurRadius: 4, offset: const Offset(0, 1))]
                : null,
          ),
          // Étiré sur toute la largeur, le libellé tient sur une ligne : il rapetisse plutôt.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(e.value,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w800, color: on ? p.ink : p.sub)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, children: [
        for (final e in items.entries) expand ? Expanded(child: seg(e)) : seg(e),
      ]),
    );
  }
}

class Pick extends StatelessWidget {
  final String label;
  final bool on;
  final Color? color;
  final IconData? icon;
  final VoidCallback onTap;
  final double side; // l'air de chaque côté du nom
  const Pick(this.label, this.on, this.onTap, {this.color, this.icon, this.side = 14, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = color ?? p.accent;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: side, vertical: 9),
        decoration: BoxDecoration(
          color: on ? c.withValues(alpha: .2) : Colors.transparent,
          border: Border.all(color: on ? c : p.line, width: 1.5),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null)
            Padding(
                padding: const EdgeInsets.only(right: 6), child: Icon(icon, size: 17, color: c)),
          Text(label,
              style: TextStyle(
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: p.ink)),
        ]),
      ),
    );
  }
}

/// `fixe` : la feuille ne défile pas d'un bloc, l'écran garde lui-même son bouton sous les yeux.
Future<T?> sheet<T>(BuildContext context, Widget child, {bool fixe = false}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: SafeArea(
            child: fixe
                ? Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), child: child)
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16), child: child)),
      ),
    );

/// Le descriptif en grand, pour le relire à voix haute : lignes gardées, interligne aéré,
/// lignes « - » en liste. Le texte enregistré ne change pas, c'est seulement l'affichage.
Widget noteBody(BuildContext context, String text,
    {double size = 18, TextAlign align = TextAlign.start}) {
  final p = Pal.of(context);
  final style = TextStyle(fontSize: size, height: 1.5, color: p.ink);
  final out = <Widget>[];
  for (final line in text.split('\n')) {
    final item = RegExp(r'^\s*[-–•]\s+(.*)$').firstMatch(line);
    out.add(Padding(
      padding: EdgeInsets.only(bottom: line.trim().isEmpty ? 0 : 7, left: item != null ? 12 : 0),
      child: item == null
          ? SelectableText(line, textAlign: align, style: style)
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('•  ', style: style.copyWith(color: p.sub)),
              Expanded(child: SelectableText(item.group(1)!, style: style)),
            ]),
    ));
  }
  return Column(
      crossAxisAlignment:
          align == TextAlign.center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: out);
}

/// Ouvre le descriptif en plein écran. Retour ou « Fermer » pour revenir à la tâche.
void openNote(BuildContext context, String title, String text) {
  final p = Pal.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.card,
        title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer', style: TextStyle(fontWeight: FontWeight.w800))),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
        child: noteBody(context, text),
      ),
    ),
  ));
}

Widget _label(BuildContext c, String s) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(s,
          style: TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w700, color: Pal.of(c).sub)),
    );

/// Les sept jours de la semaine, qu'on change d'un appui ; l'icône dit de quelles semaines,
/// quand elles diffèrent (avec ou sans les enfants).
class DayPills extends StatelessWidget {
  final List<int> on;
  final Color color;
  final ValueChanged<int> flip;
  final IconData? icon;
  final bool indent; // aligné sous le nom d'une ligne du récap
  const DayPills(this.on, this.color, this.flip, {this.icon, this.indent = true, super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(children: [
      if (indent)
        SizedBox(width: 32, child: icon == null ? null : Icon(icon, size: 19, color: color)),
      for (var i = 1; i <= 7; i++)
        Expanded(
          child: Semantics(
            button: true,
            selected: on.contains(i),
            label: cap(dayNames[i - 1]),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                flip(i);
              },
              child: Container(
                height: 36,
                margin: EdgeInsets.only(right: !indent && i == 7 ? 0 : 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on.contains(i) ? color.withValues(alpha: .18) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: on.contains(i) ? color : p.line, width: 1.5),
                ),
                child: ExcludeSemantics(
                  child: Text(dayLetters[i - 1],
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: on.contains(i) ? p.ink : p.sub)),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Création ou modification d'une tâche.
class TaskSheet extends StatefulWidget {
  final Task? task;
  // Une nouvelle tâche commencée dans la saisie rapide : son titre, son type, et si elle est
  // pour aujourd'hui.
  final String draft, draftType;
  final bool today;
  final List<int> draftDays; // les jours où elle reviendra ; vide : une seule fois
  final int draftPrio;
  final int? draftHeure; // son heure dans la journée, déjà choisie
  const TaskSheet(
      {this.task,
      this.draft = '',
      this.draftType = '',
      this.today = false,
      this.draftDays = const [],
      this.draftPrio = 2,
      this.draftHeure,
      super.key});
  @override
  State<TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<TaskSheet> {
  late final title = TextEditingController(text: widget.task?.title ?? widget.draft);
  late final note = TextEditingController(text: widget.task?.note ?? '');
  late final links = TextEditingController(text: (widget.task?.links ?? []).join('\n'));
  late final result = TextEditingController(text: widget.task?.result ?? '');
  late int priority = widget.task?.prio ?? widget.draftPrio;
  late String domain = widget.task?.cat ?? 'Mission';
  late bool call = widget.task?.call ?? false;
  late bool more = widget.task != null;
  late String kind = widget.task?.kind ?? '';

  /// Le type choisi ici ; vide tant qu'on n'y touche pas (il se devine alors de la tâche).
  late String type = taskTypes.containsKey('${widget.task?.meta['type'] ?? ''}')
      ? '${widget.task!.meta['type']}'
      : widget.draftType;
  String get _shownType => type.isNotEmpty ? type : (widget.task != null ? typeOf(widget.task!) : '');

  /// Change de type. L'unité que le type compte d'office (les approches d'une drague) suit,
  /// sauf si une autre a été écrite à la main.
  void _pickType(String k) {
    final u = unit.text.trim();
    if (u.isEmpty || u == typeUnits[_shownType]) unit.text = typeUnits[k] ?? '';
    type = k;
  }

  /// L'icône choisie à la main ; vide : elle se devine.
  late String look = '${widget.task?.meta['icone'] ?? ''}';

  /// La tâche telle qu'elle s'affichera, pour en montrer l'icône.
  Task get _shown => Task(title: title.text, domain: domain, kind: kind, call: call && domain == 'Mission', meta: {
        ...?widget.task?.meta,
        if (type.isNotEmpty) 'type': type,
        'icone': look,
      });

  /// Points par unité réglés sur cette tâche ; null : ceux de son type.
  late int? points = widget.task?.ownPoints;
  // Quand la tâche revient : '' (une seule fois), 'jours', 'mois', 'an' ou 'dates'.
  late String repeat = widget.task?.repeat ?? (widget.draftDays.isEmpty ? '' : 'jours');
  late List<int> days = widget.task?.repeatDays.toList() ??
      (widget.draftDays.isEmpty ? [DateTime.now().weekday] : widget.draftDays.toList());
  late List<String> dates = widget.task?.repeatDates.toList() ?? [];
  late List<int> kidDays = widget.task?.repeatKidDays.toList() ?? [];
  late bool splitKids = widget.task?.splitsOnKids ?? false;
  late final unit = TextEditingController(
      text: widget.task?.countUnit ?? typeUnits[widget.draftType] ?? '');
  late final goal =
      TextEditingController(text: (widget.task?.countGoal ?? 0) > 0 ? '${widget.task!.countGoal}' : '');
  late String deadline = widget.task?.deadline ?? '';

  /// Ce qu'on écrit dans la tâche pour son retour ; vide si elle ne revient pas.
  Map<String, dynamic> get _repeatMeta {
    if (repeat.isEmpty) return {};
    return {
      'repete': repeat,
      'depuis': widget.task?.meta['depuis'] ?? ymd(DateTime.now()),
      if (repeat == 'jours') 'jours': (days.toList()..sort()),
      if (repeat == 'jours' && splitKids)
        if (kidDays.isEmpty) 'jamaisAvec': true else 'joursAvec': (kidDays.toList()..sort()),
      if (repeat == 'dates') 'dates': (dates.toList()..sort()),
    };
  }

  /// Ce que le barème donne à cette tâche, d'après son type.
  int get _typePoints => store.typePointsOf(_shown);

  /// Ce qu'on écrit pour le compte à tenir, pour l'échéance et pour ses points à elle.
  Map<String, dynamic> get _extraMeta {
    final u = unit.text.trim();
    final g = int.tryParse(goal.text.trim()) ?? 0;
    return {
      if (look.isNotEmpty) 'icone': look,
      if (points != null) 'points': points,
      if (u.isNotEmpty) 'compte': u,
      if (u.isNotEmpty && g > 0) 'cible': g,
      if (deadline.length == 10 && repeat.isEmpty) 'avant': deadline,
    };
  }

  void save() {
    final t = widget.task;
    final s = t == null ? cap(title.text.trim()) : title.text.trim();
    if (s.isEmpty) return;
    final ls = links.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final isCall = call && domain == 'Mission';
    if (t == null) {
      final neuve = Task(
          title: s,
          note: note.text.trim(),
          links: ls,
          result: result.text.trim(),
          kind: kind,
          priority: priority,
          domain: domain,
          call: isCall,
          pickedOn: widget.today ? ymd(DateTime.now()) : null,
          meta: {
            if (type.isNotEmpty) 'type': type,
            if (widget.draftHeure != null) 'heures': {ymd(DateTime.now()): widget.draftHeure},
            ..._repeatMeta,
            ..._extraMeta,
          });
      store.add(neuve);
      // Ce qui était à cette heure-là passe après elle.
      if (widget.draftHeure != null) store.mettre(aPlacer(neuve, DateTime.now()), DateTime.now(), widget.draftHeure!);
    } else {
      t
        ..title = s
        ..note = note.text.trim()
        ..links = ls
        ..result = result.text.trim()
        ..kind = kind
        ..priority = priority
        ..domain = domain
        ..call = isCall;
      if (domain == 'Parking') t.pickedOn = null;
      // Son retour : réglé ici, appliqué d'un coup.
      t.meta.remove('repete');
      t.meta.remove('jours');
      t.meta.remove('joursAvec');
      t.meta.remove('jamaisAvec');
      t.meta.remove('dates');
      t.meta.remove('compte');
      t.meta.remove('cible');
      t.meta.remove('avant');
      t.meta.remove('points');
      t.meta.remove('icone');
      if (type.isNotEmpty) t.meta['type'] = type;
      t.meta.addAll(_repeatMeta);
      t.meta.addAll(_extraMeta);
      if (repeat.isNotEmpty) t.status = 'todo';
      store.touch(t);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        // Son icône : devinée du titre et du type, ou choisie d'un appui.
        ListenableBuilder(
          listenable: title,
          builder: (context, _) => IconButton(
            tooltip: 'Changer l\'icône',
            padding: EdgeInsets.zero,
            onPressed: () => sheet<void>(
                context,
                IconGrid(
                    current: look,
                    onPick: (k) {
                      setState(() => look = k);
                      Navigator.pop(context);
                    })),
            icon: TypeDot.of(_shown, size: 38),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: title,
            autofocus: t == null,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
                hintText: 'Quoi faire ?', border: InputBorder.none, hintStyle: TextStyle(color: p.sub)),
            onSubmitted: (_) => save(),
          ),
        ),
      ]),
      if (t != null && t.source.isNotEmpty)
        Text('Ajoutée par ${t.source}', style: TextStyle(color: p.sub, fontSize: 13)),
      _label(context, 'TYPE'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in typeOrder)
          Pick(typeShort(k), _shownType == k, () => setState(() => _pickType(k)),
              color: typeColor(k), icon: typeIcon(k)),
      ]),
      _label(context, 'CATÉGORIE'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in domains.entries)
          Pick(d.key, domain == d.key, () => setState(() => domain = d.key),
              color: d.value, icon: iconOf(d.key)),
      ]),
      _label(context, 'PRIORITÉ'),
      PrioPicks(priority, (i) => setState(() => priority = i)),
      _label(context, 'QUAND ELLE REVIENT'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final r in const [
          ('', 'Une seule fois'),
          ('jours', 'Jours de la semaine'),
          ('mois', 'Chaque mois'),
          ('an', 'Chaque année'),
          ('dates', 'Dates choisies'),
        ])
          Pick(r.$2, repeat == r.$1, () => setState(() => repeat = r.$1),
              color: repeat == r.$1 ? p.accent : null),
      ]),
      if (repeat == 'jours')
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            for (var i = 1; i <= 7; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() =>
                      days.contains(i) ? days.remove(i) : days.add(i)),
                  child: Container(
                    height: 42,
                    margin: const EdgeInsets.only(right: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: days.contains(i)
                          ? p.accent.withValues(alpha: .22)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                          color: days.contains(i) ? p.accent : p.line, width: 1.6),
                    ),
                    child: Text(dayLetters[i - 1],
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: days.contains(i) ? p.ink : p.sub)),
                  ),
                ),
              ),
          ]),
        ),
      if (repeat == 'jours') ...[
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Pick('Pas les mêmes jours avec les enfants', splitKids, () {
            setState(() {
              splitKids = !splitKids;
              if (splitKids && kidDays.isEmpty) {
                kidDays = days.where((d) => d <= 5).toList();
              }
            });
          }, icon: Icons.family_restroom_rounded, color: const Color(0xFFEC4899)),
        ),
        if (splitKids)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              for (var i = 1; i <= 7; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() =>
                        kidDays.contains(i) ? kidDays.remove(i) : kidDays.add(i)),
                    child: Container(
                      height: 42,
                      margin: const EdgeInsets.only(right: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: kidDays.contains(i)
                            ? const Color(0xFFEC4899).withValues(alpha: .22)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                            color: kidDays.contains(i) ? const Color(0xFFEC4899) : p.line,
                            width: 1.6),
                      ),
                      child: Text(dayLetters[i - 1],
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: kidDays.contains(i) ? p.ink : p.sub)),
                    ),
                  ),
                ),
            ]),
          ),
      ],
      if (repeat == 'jours' && splitKids && kidDays.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Jamais les semaines avec les enfants',
              style: TextStyle(fontSize: 13, color: p.sub)),
        ),
      if (repeat == 'dates') ...[
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in dates.toList()..sort())
              Pick('${dateOf(d).day}/${dateOf(d).month}', true,
                  () => setState(() => dates.remove(d)), icon: Icons.close_rounded),
            TextButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: now,
                  firstDate: DateTime(now.year - 1),
                  lastDate: DateTime(now.year + 3),
                );
                if (picked != null && mounted) {
                  setState(() {
                    final d = ymd(picked);
                    if (!dates.contains(d)) dates.add(d);
                  });
                }
              },
              icon: const Icon(Icons.event_rounded, size: 18),
              label: const Text('Ajouter une date',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ],
      if (repeat == 'mois' || repeat == 'an')
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              repeat == 'mois'
                  ? 'Elle revient le ${(widget.task?.repeatFrom ?? DateTime.now()).day} de chaque mois.'
                  : 'Elle revient chaque année, le ${(widget.task?.repeatFrom ?? DateTime.now()).day}/${(widget.task?.repeatFrom ?? DateTime.now()).month}.',
              style: TextStyle(fontSize: 13, color: p.sub)),
        ),
      _label(context, 'CE QU\'ELLE COMPTE'),
      Row(children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: unit,
            style: TextStyle(fontSize: 15, color: p.ink),
            decoration: InputDecoration(
                hintText: 'Approches, maximes, vidéos… (facultatif)',
                hintStyle: TextStyle(color: p.sub)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: goal,
            keyboardType: TextInputType.number,
            style: TextStyle(fontSize: 15, color: p.ink),
            decoration:
                InputDecoration(hintText: 'Par jour', hintStyle: TextStyle(color: p.sub)),
          ),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
            'Rempli, la case ne se coche plus toute seule : elle demande combien tu en as fait.',
            style: TextStyle(fontSize: 12.5, height: 1.35, color: p.sub)),
      ),
      if (repeat.isEmpty) ...[
        _label(context, 'À FAIRE AVANT'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pick(
              deadline.length == 10
                  ? '${dateOf(deadline).day}/${dateOf(deadline).month}/${dateOf(deadline).year}'
                  : 'Choisir une date',
              deadline.length == 10, () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: deadline.length == 10 ? dateOf(deadline) : now,
              firstDate: DateTime(now.year - 1),
              lastDate: DateTime(now.year + 3),
            );
            if (picked != null && mounted) setState(() => deadline = ymd(picked));
          }, icon: Icons.event_rounded, color: const Color(0xFFF59E0B)),
          if (deadline.length == 10)
            Pick('Sans date limite', false, () => setState(() => deadline = ''),
                icon: Icons.close_rounded),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              'L\'échéance se lit sur la ligne de la tâche, et devient rouge le dernier jour.',
              style: TextStyle(fontSize: 12.5, height: 1.35, color: p.sub)),
        ),
      ],
      if (domain == 'Mission')
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Pick('Appel ou entretien : passe devant tout', call,
              () => setState(() => call = !call),
              icon: Icons.phone_in_talk_rounded, color: domains['Mission']),
        ),
      if (!more)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextButton(
              onPressed: () => setState(() => more = true),
              child: const Text('Descriptif, liens, résultat…')),
        ),
      if (more) ...[
        // Ses sous-tâches : en ajouter, en renommer, en retirer. C'est écrit tout de suite.
        if (t != null) ...[
          const SizedBox(height: 18),
          ListenableBuilder(listenable: store, builder: (_, _) => SubList(t)),
        ],
        _label(context, 'POINTS'),
        Stepper2(
            points != null
                ? 'Réglés pour cette tâche'
                : lookOf(_shown) == 'installation'
                    ? 'Une installation ne rapporte rien'
                    : 'Ceux de son type',
            points ?? _typePoints,
            (v) => setState(() => points = v),
            sub: 'Par sous-tâche cochée, ou par chose comptée',
            max: 99),
        if (points != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                onPressed: () => setState(() => points = null),
                child: Text('Revenir à $_typePoints')),
          ),
        Row(children: [
          Expanded(child: _label(context, 'DESCRIPTIF')),
          if (note.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextButton.icon(
                  onPressed: () => openNote(context, title.text, note.text),
                  icon: const Icon(Icons.open_in_full_rounded, size: 17),
                  label: const Text('Plein écran',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800))),
            ),
        ]),
        // Le champ grandit avec son texte, 4 lignes au moins, 70 % de l'écran au plus.
        ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .7),
          child: TextField(
            controller: note,
            minLines: 4,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(height: 1.5),
            onChanged: (_) => setState(() {}), // fait apparaître « Plein écran » dès qu'il y a du texte
            decoration: InputDecoration(
                hintText: 'Descriptif, script, contexte', isDense: true, hintStyle: TextStyle(color: p.sub)),
          ),
        ),
        _label(context, 'LIENS ET VIDÉOS'),
        TextField(
          controller: links,
          minLines: 1,
          maxLines: 5,
          autocorrect: false,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
              hintText: 'Une adresse par ligne', isDense: true, hintStyle: TextStyle(color: p.sub)),
        ),
        _label(context, 'RÉSULTAT (FACULTATIF)'),
        TextField(
          controller: result,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              hintText: 'Ex. : 2 venus',
              isDense: true,
              counterText: '',
              hintStyle: TextStyle(color: p.sub)),
        ),
      ],
      const SizedBox(height: 22),
      Row(children: [
        if (t != null)
          IconButton(
              tooltip: 'Dupliquer',
              onPressed: () {
                final c = store.duplicate(t);
                Navigator.pop(context);
                sheet(context, TaskSheet(task: c));
              },
              icon: const Icon(Icons.copy_rounded)),
        if (t != null)
          IconButton(
              tooltip: 'Supprimer',
              onPressed: () {
                store.remove(t);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline)),
        if (t != null && t.status == 'done')
          TextButton(
              onPressed: () {
                store.reopen(t);
                Navigator.pop(context);
              },
              child: const Text('Remettre à faire')),
        const Spacer(),
        FilledButton(
            onPressed: save,
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16)),
            child: Text(t == null ? 'Ajouter' : 'Enregistrer',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
      ]),
    ]);
  }
}

/// Réglages de synchro GitHub.
class SyncSheet extends StatefulWidget {
  const SyncSheet({super.key});
  @override
  State<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends State<SyncSheet> {
  late final repo = TextEditingController(text: store.repo);
  late final token = TextEditingController(text: store.token);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store, alertes, miseAJour]),
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Text('Réglages', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        _label(context, 'APPARENCE'),
        Segmented(const {'system': 'Système', 'light': 'Clair', 'dark': 'Sombre', 'auto': 'Horaire'},
            store.themeMode, store.setThemeMode,
            expand: true),
        if (store.themeMode == 'auto') ...[
          const SizedBox(height: 8),
          Stepper2('Sombre à partir de (h)', store.darkFrom, (v) => store.setThemeHours(dark: v),
              max: 23),
          Stepper2('Clair à partir de (h)', store.lightFrom, (v) => store.setThemeHours(light: v),
              max: 23),
        ],
        _label(context, 'VUE DE L\'AGENDA À L\'OUVERTURE'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in const [
            ('jour', 'Jour'),
            ('semaine', 'Semaine'),
            ('mois', 'Mois'),
            ('annee', 'Année')
          ])
            Pick(v.$2, store.agendaView == v.$1, () => store.setAgendaView(v.$1)),
        ]),
        if (alertes.connu) ...[
          _label(context, 'NOTIFICATIONS'),
          const AlertesReglages(),
        ],
        if (miseAJour.installee != null) ...[
          _label(context, 'VERSION'),
          const MiseAJourReglages(),
        ],
        _label(context, 'AGENDAS GOOGLE'),
        const GoogleSection(),
        _label(context, 'WIDGET ANDROID'),
        Stepper2('Opacité du fond (%)', store.widgetOpacity, store.setWidgetOpacity,
            step: 10, max: 100),
        const SizedBox(height: 6),
        Text('Priorités du To do affichées', style: TextStyle(fontSize: 15, color: p.ink)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < prioNames.length; i++)
            Pick(prioNames[i], store.widgetPrios.contains(i), () => store.toggleWidgetPrio(i),
                color: prioColors[i]),
        ]),
        _label(context, 'POINTS PAR TYPE DE TÂCHE'),
        Text(
            'Ce que rapporte chaque chose faite. Pas de cible : les points s\'additionnent, '
            'et le tableau de bord montre où tu en es, semaine après semaine.',
            style: TextStyle(color: p.sub)),
        const SizedBox(height: 6),
        for (final k in pointTypes.entries)
          Stepper2(k.value.$1, store.schedule.typePts[k.key] ?? k.value.$3,
              (v) => store.setTypePoints(k.key, v),
              sub: k.value.$2, max: 20),
        _label(context, 'SYNCHRONISATION'),
        Text(
            'Tes tâches vivent dans un fichier d\'un dépôt GitHub privé. Le téléphone, le web et tes sessions Claude lisent et écrivent le même.',
            style: TextStyle(color: p.sub)),
        const SizedBox(height: 14),
        if (store.linked)
          OutlinedButton.icon(
              onPressed: () => sheet(context, const LinkOtherSheet()),
              icon: const Icon(Icons.qr_code_2_rounded),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              label: const Text('Relier un autre appareil',
                  style: TextStyle(fontWeight: FontWeight.w800)))
        else ...[
          FilledButton.icon(
              onPressed: () async {
                final nav = Navigator.of(context);
                if (await sheet<bool>(context, const ReceiveLinkSheet()) == true) nav.pop();
              },
              icon: const Icon(Icons.link_rounded),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              label: const Text('Relier avec un code de liaison',
                  style: TextStyle(fontWeight: FontWeight.w800))),
          const SizedBox(height: 6),
          Text('Le code se fait sur un appareil déjà relié : Réglages → Relier un autre appareil. '
              'Ou bien, à la main :',
              style: TextStyle(color: p.sub, fontSize: 13)),
        ],
        const SizedBox(height: 14),
        TextField(
            controller: repo,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Dépôt', hintText: 'compte/bim-data')),
        const SizedBox(height: 10),
        TextField(
            controller: token,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Jeton d\'accès GitHub')),
        const SizedBox(height: 14),
        // Relié : le signe vert suffit. Sinon, la croix, et ce qui ne va pas.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SyncSign(),
          if (!store.connected) ...[
            const SizedBox(width: 9),
            Expanded(
              child: Text(store.offWhy,
                  style: TextStyle(color: prioColors[0], fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
        const SizedBox(height: 14),
        FilledButton(
            onPressed: store.syncState == 'sync'
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    FocusScope.of(context).unfocus();
                    await store.setLink(repo.text, token.text);
                    notes.sync();
                    if (store.syncState != 'ok') return;
                    // Réussi : on ferme et on dit ce qui est arrivé.
                    nav.pop();
                    final blocks = store.schedule.blocks.where((b) => b.fixed).length;
                    messenger.showSnackBar(SnackBar(
                        duration: const Duration(seconds: 6),
                        content: Text('Relié à GitHub : ${store.openTasks.length} tâches, '
                            '$blocks blocs fixes dans l\'Agenda.')));
                  },
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: Text(
                store.syncState == 'sync' ? 'Synchronisation…' : 'Relier et synchroniser',
                style: const TextStyle(fontWeight: FontWeight.w800))),
      ]),
    );
  }
}

/// Une ligne de réglage : un libellé, moins, la valeur, plus.
class Stepper2 extends StatelessWidget {
  final String label;
  final String? sub; // précision sous le libellé
  final int value, step;
  final int? max;
  final ValueChanged<int> onChanged;
  const Stepper2(this.label, this.value, this.onChanged,
      {this.step = 1, this.max, this.sub, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(children: [
      Expanded(
          child: sub == null
              ? Text(label, style: TextStyle(fontSize: 15, color: p.ink))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(fontSize: 15, color: p.ink)),
                  Text(sub!, style: TextStyle(fontSize: 12.5, color: p.sub)),
                ])),
      IconButton(
          tooltip: 'Moins',
          visualDensity: VisualDensity.compact,
          onPressed: value <= 0 ? null : () => onChanged(value - step),
          icon: const Icon(Icons.remove_circle_outline)),
      SizedBox(
          width: 38,
          child: Text('$value',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink))),
      IconButton(
          tooltip: 'Plus',
          visualDensity: VisualDensity.compact,
          onPressed: max != null && value >= max! ? null : () => onChanged(value + step),
          icon: const Icon(Icons.add_circle_outline)),
    ]);
  }
}

/// Avancement des sous-tâches : « 2/5 » et une petite barre.
class SubProgress extends StatelessWidget {
  final Task task;
  final double width;
  const SubProgress(this.task, {this.width = 44, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task;
    // Une tâche qui revient repart de zéro chaque jour : on compte les cases du jour.
    final n = t.subsDoneOn(DateTime.now());
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$n/${t.subs.length}',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
      const SizedBox(width: 6),
      SizedBox(
        width: width,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
              value: n / t.subs.length,
              minHeight: 5,
              backgroundColor: p.line,
              color: const Color(0xFF22C55E)),
        ),
      ),
    ]);
  }
}

/// Une case à cocher ronde de sous-tâche.
class SubCheck extends StatelessWidget {
  final Task task;
  final Sub sub;
  final VoidCallback? onChanged;
  const SubCheck(this.task, this.sub, {this.onChanged, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    // Cochée aujourd'hui : la case d'une tâche qui revient ne tient qu'un jour.
    final on = task.subDoneOn(sub, DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        store.toggleSub(task, sub);
        onChanged?.call();
        // Une prise d'échauffement cochée : on note tout de suite son score.
        if (task.whole && sub.done && !sub.noted) {
          await askPrise(context, task, sub);
          onChanged?.call();
        } else if (task.kindOf == 'rue' && sub.done && sub.data.isEmpty) {
          await askBlock(context, task, sub);
          onChanged?.call();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 22, color: on ? const Color(0xFF22C55E) : p.sub),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(sub.title,
                  style: TextStyle(
                      fontSize: 15,
                      color: on ? p.sub : p.ink,
                      decoration: on ? TextDecoration.lineThrough : null)),
            ),
          ),
          if (task.whole || task.kindOf == 'rue') ScorePill(task, sub, onChanged: onChanged),
        ]),
      ),
    );
  }
}

/// Les sous-tâches d'une tâche dépliée : cases à cocher, ajout à la chaîne, duplication.
class SubList extends StatefulWidget {
  final Task task;
  const SubList(this.task, {super.key});
  @override
  State<SubList> createState() => _SubListState();
}

class _SubListState extends State<SubList> {
  final field = TextEditingController();
  final focus = FocusNode();
  final rename = TextEditingController();
  Sub? editing; // sous-tâche en cours de renommage

  void endRename(String v) {
    final s = editing;
    if (s == null) return;
    setState(() => editing = null);
    store.renameSub(widget.task, s, v);
  }

  void add([int count = 1]) {
    final t = widget.task;
    final s = field.text.trim().isEmpty && count > 1 ? t.title : field.text;
    if (s.trim().isEmpty) return;
    store.addSubs(t, s, count);
    field.clear();
    focus.requestFocus(); // le champ reste ouvert pour en saisir plusieurs d'affilée
  }

  @override
  void dispose() {
    field.dispose();
    rename.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = widget.task;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (t.subs.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Text('SOUS-TÂCHES',
                style: TextStyle(
                    fontSize: 12, letterSpacing: .6, fontWeight: FontWeight.w800, color: p.sub)),
            const Spacer(),
            SubProgress(t, width: 70),
          ]),
        ),
      for (final s in t.subs)
        Row(children: [
          Expanded(
            child: identical(editing, s)
                ? TextField(
                    controller: rename,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontSize: 15),
                    decoration: const InputDecoration(isDense: true),
                    onSubmitted: (v) => endRename(v),
                    onTapOutside: (_) => endRename(rename.text),
                  )
                : SubCheck(t, s),
          ),
          if (!identical(editing, s))
            IconButton(
                tooltip: 'Renommer la sous-tâche',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                      editing = s;
                      rename.text = s.title;
                      rename.selection =
                          TextSelection(baseOffset: 0, extentOffset: s.title.length);
                    }),
                icon: Icon(Icons.edit_rounded, size: 17, color: p.sub)),
          IconButton(
              tooltip: 'Retirer la sous-tâche',
              visualDensity: VisualDensity.compact,
              onPressed: () => store.removeSub(t, s),
              icon: Icon(Icons.close_rounded, size: 18, color: p.sub)),
        ]),
      Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.only(left: 10),
        decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.line)),
        child: Row(children: [
          Icon(Icons.add_rounded, size: 20, color: p.sub),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: field,
              focusNode: focus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                  hintText: 'Ajouter une sous-tâche',
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintStyle: TextStyle(color: p.sub)),
              onSubmitted: (_) => add(),
            ),
          ),
          PopupMenuButton<int>(
            tooltip: 'Dupliquer en N sous-tâches',
            onSelected: add,
            itemBuilder: (_) => [
              PopupMenuItem(
                  enabled: false,
                  height: 34,
                  child: Text('Dupliquer en N sous-tâches',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800, color: p.sub))),
              for (final n in const [2, 3, 4, 5, 6, 7, 8, 10, 12, 15, 20])
                PopupMenuItem(value: n, height: 38, child: Text('× $n')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.copy_all_rounded, size: 18, color: p.sub),
                const SizedBox(width: 4),
                Text('× N',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800, color: p.sub)),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Le contenu d'une tâche : descriptif complet, vidéos, images et liens.
class TaskBody extends StatelessWidget {
  final Task task;
  final TextAlign align;
  final bool hideNote;
  const TaskBody(this.task, {this.hideNote = false, this.align = TextAlign.start, super.key});

  static bool _is(String u, List<String> ext) {
    final path = (Uri.tryParse(u)?.path ?? u).toLowerCase();
    return ext.any(path.endsWith);
  }

  static String _host(String u) {
    final h = Uri.tryParse(u)?.host.replaceFirst('www.', '') ?? '';
    if (h.contains('youtu')) return 'YouTube';
    if (h.contains('instagram')) return 'Instagram';
    if (h.contains('tiktok')) return 'TikTok';
    if (h.contains('facebook') || h == 'fb.watch') return 'Facebook';
    return h.isEmpty ? u : h;
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final t = task;
    // Un échauffement est un défi : sa fiche remplace le descriptif.
    if (t.whole) return DefiCard(t, align: align);
    return Column(
        crossAxisAlignment:
            align == TextAlign.center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hideNote && t.consignes.isNotEmpty) noteBody(context, t.consignes, size: 13.5, align: align),
          if (!hideNote && t.consignes.length > 320)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: IconButton(
                  onPressed: () => openNote(context, t.title, t.consignes),
                  tooltip: 'Plein écran',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.open_in_full_rounded, size: 18, color: p.sub)),
            ),
          for (final u in t.links)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _is(u, ['.mp4', '.mov', '.webm', '.m4v'])
                  ? InlineVideo(u)
                  : _is(u, ['.png', '.jpg', '.jpeg', '.webp', '.gif'])
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: u.startsWith('media/')
                              ? PrivateImage(u)
                              : Image.network(u,
                                  errorBuilder: (c, e, s) => Text('Image introuvable',
                                      style: TextStyle(color: p.sub))))
                      : u.startsWith('media/')
                          ? Text(u.substring(6), style: TextStyle(color: p.sub))
                      : OutlinedButton.icon(
                          onPressed: () => launchUrl(Uri.parse(u),
                              mode: LaunchMode.externalApplication),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: Text(_host(u), overflow: TextOverflow.ellipsis)),
            ),
        ]);
  }
}

/// Une image privée du dépôt de données.
class PrivateImage extends StatefulWidget {
  final String path;
  const PrivateImage(this.path, {super.key});
  @override
  State<PrivateImage> createState() => _PrivateImageState();
}

class _PrivateImageState extends State<PrivateImage> {
  late final Future<Uint8List> bytes = store.media(widget.path);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: bytes,
        builder: (c, s) => s.hasData
            ? Image.memory(s.data!)
            : Padding(
                padding: const EdgeInsets.all(12),
                child: s.hasError
                    ? Text('${s.error}', style: TextStyle(color: Pal.of(c).sub))
                    : const Center(child: CircularProgressIndicator())),
      );
}

/// Une vidéo lue dans la tâche. Elle ne se charge qu'au premier toucher.
/// Une adresse « media/… » désigne un fichier privé du dépôt de données.
class InlineVideo extends StatefulWidget {
  final String url;
  const InlineVideo(this.url, {super.key});
  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> {
  VideoPlayerController? c;
  String? error;
  bool loading = false;

  Future<void> toggle() async {
    if (loading) return;
    if (c != null) {
      c!.value.isPlaying ? c!.pause() : c!.play();
      return;
    }
    setState(() => loading = true);
    try {
      final u = widget.url;
      final v = u.startsWith('media/')
          ? await privateVideo(u, () => store.media(u))
          : VideoPlayerController.networkUrl(Uri.parse(u));
      await v.initialize();
      v.addListener(() {
        if (mounted) setState(() {});
      });
      c = v;
    } catch (e) {
      debugPrint('Bim vidéo : $e');
      error = e is String ? e : 'Vidéo illisible';
    }
    if (mounted) setState(() => loading = false);
    // Le navigateur peut refuser la lecture automatique : un second toucher la lance.
    c?.play().catchError((_) {});
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = c != null && c!.value.isInitialized;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: GestureDetector(
        onTap: error == null ? toggle : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: AspectRatio(
            aspectRatio: ready ? c!.value.aspectRatio : 16 / 9,
            child: Stack(alignment: Alignment.center, children: [
              const ColoredBox(color: Colors.black, child: SizedBox.expand()),
              if (ready) VideoPlayer(c!),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70)))
              else if (loading)
                const CircularProgressIndicator(color: Colors.white)
              else if (!ready || !c!.value.isPlaying)
                const Icon(Icons.play_circle_fill, size: 64, color: Colors.white),
              if (ready)
                Align(
                    alignment: Alignment.bottomCenter,
                    child: VideoProgressIndicator(c!, allowScrubbing: true)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Demande le score d'une prise : les secondes tenues avant le premier « euh ».
Future<void> askScore(BuildContext context, Task t, Sub s) async {
  final c = TextEditingController(text: s.result);
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(s.title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
            labelText: 'Score', hintText: 'Secondes avant le premier « euh »', suffixText: 's'),
        onSubmitted: (x) => Navigator.pop(ctx, x),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Plus tard')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Noter')),
      ],
    ),
  );
  if (v != null) store.setSubResult(t, s, v);
}

/// Pastille du score d'une prise ; un appui permet de le corriger.
class ScorePill extends StatelessWidget {
  final Task task;
  final Sub sub;
  final VoidCallback? onChanged;
  const ScorePill(this.task, this.sub, {this.onChanged, super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final rue = task.kindOf == 'rue';
    final has = rue ? sub.data.isNotEmpty : sub.noted;
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: () async {
        await (rue ? askBlock(context, task, sub) : askPrise(context, task, sub));
        onChanged?.call();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99), border: Border.all(color: p.line)),
        child: Text(
            rue
                ? (has ? (sub.blockSummary.isEmpty ? 'Noté' : sub.blockSummary) : 'Résultat')
                : priseSummary(sub),
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w800, color: has ? p.ink : p.sub)),
      ),
    );
  }
}

/// Bilan d'un bloc de rue : des champs à remplir, les chiffres au clavier numérique.
Future<void> askBlock(BuildContext context, Task t, Sub s) async {
  final c = {
    for (final f in blockFields) f.$1: TextEditingController(text: '${s.data[f.$1] ?? ''}')
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(s.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final f in blockFields)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: c[f.$1],
                autofocus: f.$1 == blockFields.first.$1,
                keyboardType: f.$3 ? TextInputType.number : TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                minLines: 1,
                maxLines: f.$3 ? 1 : 3,
                decoration: InputDecoration(labelText: f.$2, isDense: true),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Plus tard')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Noter')),
      ],
    ),
  );
  if (ok != true) return;
  final d = <String, dynamic>{};
  for (final f in blockFields) {
    final v = c[f.$1]!.text.trim();
    if (v.isEmpty) continue;
    if (f.$3) {
      final n = int.tryParse(v);
      if (n != null) d[f.$1] = n;
    } else {
      d[f.$1] = v;
    }
  }
  store.setSubData(t, s, d);
}
