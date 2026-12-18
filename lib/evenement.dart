// Un événement de ses agendas Google : le lire, l'ajouter, le modifier, le supprimer. Ce qu'il
// change se voit tout de suite dans Bim, et part dans Google par le Mac (lib/google.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'contacts.dart';
import 'gestes.dart';
import 'google.dart';
import 'models.dart';
import 'rappels.dart';
import 'types.dart';
import 'ui.dart';

/// Un événement, à un appui : quand, où, quel compte, et de quoi le changer ou rejoindre la visio.
void openGoogle(BuildContext context, Map<String, dynamic> e) => sheet(context, _EventCard(e));

/// La saisie : un nouvel événement (au jour donné), ou celui qu'on modifie.
void openEvent(BuildContext context, {Map<String, dynamic>? event, DateTime? day}) =>
    sheet(context, EventSheet(event: event, day: day));

class _EventCard extends StatelessWidget {
  final Map<String, dynamic> e;
  const _EventCard(this.e);

  String get when {
    final w = whole(e);
    final all = w['j'] == true, s = (w['s'] as num).toInt(), end = (w['e'] as num).toInt();
    final from = longDate(dateOf('${w['d']}'));
    if (w['d'] == w['f']) {
      return '$from, ${all ? 'toute la journée' : end > s ? 'de ${hm(s)} à ${hm(end)}' : 'à ${hm(s)}'}';
    }
    final to = longDate(dateOf('${w['f']}')).toLowerCase();
    return all ? 'Du ${from.toLowerCase()} au $to' : '$from à ${hm(s)}, jusqu\'au $to à ${hm(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final guests = (e['i'] as num?)?.toInt() ?? 0;
    final waits = agendas.waits(e);
    final can = agendas.writes('${e['a']}') && '${e['u'] ?? ''}'.isNotEmpty && !waits;
    final g = eventGenre('${e['t']}');
    final kind = reminderGenres[g.genre];
    // Le lieu : une adresse s'ouvre dans Google Maps, un numéro s'appelle.
    final place = '${e['l'] ?? ''}'.trim();
    final tel = isPhone(place);
    final visio = '${e['v'] ?? ''}'.startsWith('https://');
    Widget line(IconData icon, String text, {VoidCallback? onTap, Color? tint}) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: tint ?? p.sub),
            const SizedBox(width: 12),
            Expanded(
                child: onTap == null
                    ? SelectableText(text, style: TextStyle(fontSize: 15, height: 1.3, color: p.ink))
                    : GestureDetector(
                        onTap: onTap,
                        child: Text(text,
                            style: TextStyle(
                                fontSize: 15,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: tint,
                                decoration: TextDecoration.underline,
                                decorationColor: tint)))),
          ]),
        );
    final edit = can && guests != 2;
    final buttons = <Widget>[
      if (edit)
        OutlinedButton.icon(
            onPressed: () {
              final nav = Navigator.of(context);
              nav.pop();
              openEvent(nav.context, event: e);
            },
            icon: const Icon(Icons.edit_rounded, size: 20),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            label: const Text('Modifier', style: TextStyle(fontWeight: FontWeight.w800))),
      if (visio)
        FilledButton.icon(
            onPressed: () => launchUrl(Uri.parse('${e['v']}'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.videocam_rounded),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            label: const Text('Rejoindre', style: TextStyle(fontWeight: FontWeight.w800)))
      else if (place.isNotEmpty && tel)
        FilledButton.icon(
            onPressed: () => callNumber(place),
            icon: const Icon(Icons.call_rounded),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            label: const Text('Appeler', style: TextStyle(fontWeight: FontWeight.w800)))
      else if (place.isNotEmpty)
        FilledButton.icon(
            onPressed: () => goTo(place),
            icon: const Icon(Icons.directions_rounded),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            label: const Text('Y aller', style: TextStyle(fontWeight: FontWeight.w800))),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Icon(kind?.$3 ?? Icons.event_rounded, color: kind?.$4 ?? agendas.colorOf('${e['a']}'), size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Text(g.name,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink)),
        ),
        if (can)
          IconButton(
              tooltip: 'Supprimer',
              onPressed: () => _delete(context),
              icon: Icon(Icons.delete_outline_rounded, color: prioColors[0])),
      ]),
      line(Icons.schedule_rounded, when),
      if (e['o'] != null) line(Icons.repeat_rounded, 'Se répète'),
      if (place.isNotEmpty)
        tel
            ? line(Icons.call_rounded, place,
                onTap: () => callNumber(place), tint: reminderGenres['appel']!.$4)
            : line(Icons.place_rounded, place,
                onTap: () => openPlace(place), tint: const Color(0xFF2563EB)),
      line(Icons.account_circle_rounded, agendas.nameOf('${e['a']}')),
      if (waits) line(Icons.sync_rounded, 'Part dans Google d\'ici une minute, ton Mac allumé'),
      if (can && guests == 2)
        line(Icons.group_rounded, 'Quelqu\'un d\'autre l\'organise : lui seul peut le modifier'),
      if (buttons.isNotEmpty) ...[
        const SizedBox(height: 18),
        Row(children: [
          for (final (i, b) in buttons.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: b),
          ],
        ]),
      ],
    ]);
  }

  Future<void> _delete(BuildContext context) async {
    final guests = (e['i'] as num?)?.toInt() ?? 0;
    final rest = await askWhich(context,
        title: 'Supprimer « ${eventGenre('${e['t']}').name} » ?',
        text: 'Il disparaît aussi de Google.'
            '${guests == 1 ? ' Les invités seront prévenus.' : guests == 2 ? ' La personne qui l\'organise verra que tu ne viens pas.' : ''}',
        series: e['o'] != null,
        yes: 'Supprimer');
    if (rest == null || !context.mounted) return;
    HapticFeedback.mediumImpact();
    agendas.delete(e, rest: rest);
    Navigator.pop(context);
  }
}

/// La question avant de toucher Google : null pour renoncer ; dans une série, `true` pour ce
/// passage et tous les suivants.
Future<bool?> askWhich(BuildContext context,
        {required String title, required String text, required bool series, required String yes}) =>
    showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: text.isEmpty ? null : Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(series ? 'Celui-ci seulement' : yes)),
          if (series)
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Celui-ci et les suivants')),
        ],
      ),
    );

class EventSheet extends StatefulWidget {
  final Map<String, dynamic>? event;
  final DateTime? day;
  const EventSheet({this.event, this.day, super.key});
  @override
  State<EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends State<EventSheet> {
  late final Map<String, dynamic>? was = widget.event == null ? null : whole(widget.event!);
  // Son genre : l'émoji en tête de son nom (ou deviné) ; le champ ne montre que le nom.
  late final g0 = eventGenre('${was?['t'] ?? ''}');
  late String? genre = g0.genre;
  late final title = TextEditingController(text: was == null ? '' : g0.name);
  late final place = TextEditingController(text: '${was?['l'] ?? ''}');
  final focus = FocusNode();
  bool need = false; // « Enregistrer » pressé alors que rien n'est écrit
  late bool all = was?['j'] == true;
  late DateTime from, to; // début et fin ; à la journée entière, le dernier jour est compris
  late String agenda;

  @override
  void initState() {
    super.initState();
    final w = was;
    DateTime at(String d, num m) {
      final x = dateOf(d);
      return DateTime(x.year, x.month, x.day, m ~/ 60, (m % 60).toInt());
    }

    if (w != null) {
      from = at('${w['d']}', w['s'] as num);
      to = at('${w['f']}', w['e'] as num);
    } else {
      // L'heure ronde qui vient, pour une heure.
      final n = DateTime.now(), d = widget.day ?? n;
      from = DateTime(d.year, d.month, d.day, n.hour + 1);
      if (widget.day != null && ymd(from) != ymd(d)) from = DateTime(d.year, d.month, d.day, 9);
      to = from.add(const Duration(hours: 1));
    }
    final can = agendas.writable;
    agenda = widget.event != null
        ? '${widget.event!['a']}'
        : can.any((a) => a['id'] == agendas.lastAgenda)
            ? agendas.lastAgenda
            : '${can.firstOrNull?['id'] ?? ''}';
  }

  @override
  void dispose() {
    title.dispose();
    place.dispose();
    focus.dispose();
    super.dispose();
  }

  /// Déplacer le début déplace la fin d'autant ; une fin avant le début n'a pas de sens.
  void setFrom(DateTime d) => setState(() {
        to = DateTime(d.year, d.month, d.day, d.hour, d.minute + to.difference(from).inMinutes);
        from = d;
      });
  void setTo(DateTime d) => setState(() => to = d.isBefore(from) ? from : d);

  Future<void> pickDay(DateTime d, ValueChanged<DateTime> set) async {
    final now = DateTime.now();
    final x = await showDatePicker(
        context: context,
        initialDate: d,
        firstDate: DateTime(now.year - 2),
        lastDate: DateTime(now.year + 5));
    if (x != null) set(DateTime(x.year, x.month, x.day, d.hour, d.minute));
  }

  Future<void> pickTime(DateTime d, ValueChanged<DateTime> set) async {
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: d.hour, minute: d.minute));
    if (t != null) set(DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> save() async {
    final s = title.text.trim();
    if (s.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => need = true);
      focus.requestFocus();
      return;
    }
    final l = place.text.trim();
    final name = widget.event == null ? cap(s) : s;
    // Le genre part dans Google avec le nom, en émoji. Un genre seulement deviné, qu'on n'a pas
    // changé, ne touche pas au nom.
    final t = genre == g0.genre && !g0.mark && widget.event != null ? name : withGenre(name, genre);
    final ev = <String, dynamic>{
      't': t,
      'l': l.length > 200 ? l.substring(0, 200) : l,
      if (all) 'j': true,
      'd': ymd(from),
      's': all ? 0 : from.hour * 60 + from.minute,
      'f': ymd(to),
      'e': all ? 0 : to.hour * 60 + to.minute,
    };
    final e = widget.event;
    if (e == null) {
      agendas.create(agenda, ev);
    } else {
      final same = ev.keys.every((k) => ev[k] == was![k]) && (was!['j'] == true) == all;
      if (same) return Navigator.pop(context);
      var rest = false;
      if (e['o'] != null || e['i'] == 1) {
        final r = await askWhich(context,
            title: e['o'] != null ? 'Modifier lesquels ?' : 'Modifier « ${e['t']} » ?',
            text: e['i'] == 1 ? 'Les invités seront prévenus.' : '',
            series: e['o'] != null,
            yes: 'Modifier');
        if (r == null) return;
        rest = r;
      }
      agendas.edit(e, ev, rest: rest);
    }
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    final says = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    says
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
          duration: Duration(seconds: 3), content: Text('C\'est noté. Google suit d\'ici une minute.')));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final kind = reminderGenres[genre];
    final red = need
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: prioColors[0], width: 1.5))
        : null;
    Widget chip(String label, VoidCallback onTap, int flex) => Expanded(
          flex: flex,
          child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
                  side: BorderSide(color: p.line, width: 1.5)),
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, color: p.ink))),
        );
    String day(DateTime d) =>
        '${cap(dayNames[d.weekday - 1].substring(0, 3))}. ${d.day} ${monthNames[d.month - 1]}';
    Widget row(String name, DateTime d, ValueChanged<DateTime> set) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            SizedBox(
                width: 50,
                child: Text(name, style: TextStyle(fontWeight: FontWeight.w800, color: p.sub))),
            chip(day(d), () => pickDay(d, set), 3),
            if (!all) ...[
              const SizedBox(width: 8),
              chip(hm(d.hour * 60 + d.minute), () => pickTime(d, set), 2),
            ],
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Icon(kind?.$3 ?? Icons.edit_calendar_rounded,
              key: ValueKey(genre), color: kind?.$4 ?? agendas.colorOf(agenda), size: 26),
        ),
        const SizedBox(width: 10),
        Text(kind?.$1 ?? (widget.event == null ? 'Nouvel événement' : 'Modifier'),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      ]),
      const SizedBox(height: 12),
      GenrePicker(genre, (k) => setState(() => genre = k), order: eventGenreOrder, clearable: true),
      const SizedBox(height: 14),
      TextField(
        controller: title,
        focusNode: focus,
        autofocus: widget.event == null,
        onChanged: (_) => setState(() => need = false),
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => save(),
        style: TextStyle(fontSize: 17, color: p.ink),
        decoration: InputDecoration(
            enabledBorder: red,
            focusedBorder: red,
            hintText: need ? 'Écris d\'abord son nom ici' : 'Son nom',
            hintStyle: TextStyle(color: need ? prioColors[0] : p.sub)),
      ),
      row('Début', from, setFrom),
      row('Fin', to, setTo),
      Row(children: [
        Expanded(
            child: Text('Toute la journée',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink))),
        Switch(
            value: all,
            onChanged: (v) => setState(() {
                  all = v;
                  // À la journée, minuit du lendemain ne compte pas comme un jour de plus.
                  if (v && to.hour == 0 && to.minute == 0 && ymd(to) != ymd(from)) {
                    to = DateTime(to.year, to.month, to.day - 1);
                  }
                  if (!v && !to.isAfter(from)) to = from.add(const Duration(hours: 1));
                })),
      ]),
      // Un appel : le numéro (pris dans les contacts) ; sinon l'adresse, qui s'ouvrira dans Maps.
      if (genre == 'appel')
        TextField(
          controller: place,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
              hintText: 'Numéro',
              hintStyle: TextStyle(color: p.sub),
              prefixIcon: const Icon(Icons.call_rounded),
              suffixIcon: canPickContact
                  ? IconButton(
                      tooltip: 'Choisir dans mes contacts',
                      onPressed: () async {
                        final c = await pickContact();
                        if (c == null || !mounted) return;
                        setState(() {
                          place.text = c.tel;
                          if (title.text.trim().isEmpty && c.name.isNotEmpty) title.text = 'Appeler ${c.name}';
                        });
                      },
                      icon: Icon(Icons.contacts_rounded, color: kind?.$4))
                  : null),
        )
      else
        TextField(
          controller: place,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              hintText: 'Adresse',
              hintStyle: TextStyle(color: p.sub),
              prefixIcon: const Icon(Icons.place_rounded)),
        ),
      // Dans quel agenda : on ne change pas d'agenda un événement qui existe déjà.
      if (widget.event == null && agendas.writable.length > 1) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in agendas.writable)
            ChoiceChip(
                selected: agenda == a['id'],
                onSelected: (_) => setState(() => agenda = '${a['id']}'),
                showCheckmark: false,
                avatar: Icon(Icons.event_rounded, size: 18, color: agendas.colorOf('${a['id']}')),
                label: Text('${a['nom']}', style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ],
      const SizedBox(height: 16),
      FilledButton(
          onPressed: save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          child: Text(widget.event == null ? 'Ajouter' : 'Enregistrer',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
    ]);
  }
}

/// Un changement que Google a refusé : ce qui n'a pas marché, et une croix quand c'est lu.
class RefusalLine extends StatelessWidget {
  final String id;
  final Map<String, dynamic> r;
  const RefusalLine(this.id, this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final what = switch (r['op']) { 'ajout' => 'ajouté', 'suppr' => 'supprimé', _ => 'modifié' };
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 8, 4, 8),
      child: Row(children: [
        Icon(Icons.error_outline_rounded, size: 21, color: prioColors[0]),
        const SizedBox(width: 11),
        Expanded(
          child: Text('« ${r['t']} » n\'a pas été $what dans Google. ${r['erreur']}.',
              style: TextStyle(fontSize: 13.5, height: 1.3, color: p.ink)),
        ),
        IconButton(
            tooltip: 'J\'ai lu',
            onPressed: () => agendas.hush(id),
            icon: Icon(Icons.close_rounded, size: 20, color: p.sub)),
      ]),
    );
  }
}
