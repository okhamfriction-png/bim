// L'heure qu'il est et la date, en haut de l'écran (nulle part ailleurs), et ce qui avance avec elles. Au bureau : l'en-tête d'App.svelte, et
// `app.now` dans store.svelte.js.
import 'dart:async';

import 'package:flutter/material.dart';

import 'models.dart' show shortMonths;
import 'ui.dart';

String heureChiffres(int minutes) =>
    "${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}";

String heureHorloge(DateTime d) => heureChiffres(d.hour * 60 + d.minute);

/// « Vendredi » et « 1er janvier » ; « Ven. » et « 1er janv. » quand la place manque.
(String, String) dateHorloge(DateTime d, {bool court = false}) {
  final j = cap(dayNames[d.weekday - 1]);
  return (
    court ? '${j.substring(0, 3)}.' : j,
    '${d.day == 1 ? '1er' : d.day} ${(court ? shortMonths : monthNames)[d.month - 1]}',
  );
}

/// Se redessine quand la minute change. On regarde chaque seconde : juste à la seconde près, même après une veille.
mixin ChaqueMinute<T extends StatefulWidget> on State<T> {
  static int _lue() => DateTime.now().millisecondsSinceEpoch ~/ 60000;
  int _minute = _lue();
  late final Timer _seconde;

  @override
  void initState() {
    super.initState();
    _seconde = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_lue() == _minute) return;
      _minute = _lue();
      minutePassee();
    });
  }

  void minutePassee() => setState(() {});

  @override
  void dispose() {
    _seconde.cancel();
    super.dispose();
  }
}

class Horloge extends StatefulWidget {
  /// Peu de place : jour et mois abrégés, plutôt que tout en plus petit.
  final bool court;
  const Horloge({this.court = false, super.key});
  @override
  State<Horloge> createState() => _HorlogeState();
}

class _HorlogeState extends State<Horloge> with ChaqueMinute {
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final d = DateTime.now();
    final h = heureHorloge(d);
    final (jour, date) = dateHorloge(d, court: widget.court);
    final (jourDit, dateDite) = dateHorloge(d);
    return Semantics(
      label: '$jourDit $dateDite, il est $h',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(h,
            maxLines: 1,
            style: TextStyle(
                fontSize: 27,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: p.ink)),
        const SizedBox(width: 10),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(jour,
              maxLines: 1,
              style: TextStyle(fontSize: 14.5, height: 1.15, fontWeight: FontWeight.w800, color: p.ink)),
          Text(date,
              maxLines: 1,
              style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w600, color: p.sub)),
        ]),
      ]),
    );
  }
}
