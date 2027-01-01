// L'heure qu'il est, en haut de l'écran, et ce qui avance avec elle. Au bureau : l'en-tête d'App.svelte, et
// `app.now` dans store.svelte.js.
import 'dart:async';

import 'package:flutter/material.dart';

import 'ui.dart';

String heureChiffres(int minutes) =>
    "${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}";

String heureHorloge(DateTime d) => heureChiffres(d.hour * 60 + d.minute);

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
  const Horloge({super.key});
  @override
  State<Horloge> createState() => _HorlogeState();
}

class _HorlogeState extends State<Horloge> with ChaqueMinute {
  @override
  Widget build(BuildContext context) {
    final h = heureHorloge(DateTime.now());
    return Semantics(
      label: 'Il est $h',
      excludeSemantics: true,
      child: Text(h,
          maxLines: 1,
          style: TextStyle(
              fontSize: 21,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: Pal.of(context).ink)),
    );
  }
}
