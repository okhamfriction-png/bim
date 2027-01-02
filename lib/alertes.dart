// Prévenir à l'heure de chaque chose à faire, sur le téléphone. Ici, le plan : quoi annoncer, et quand. Android
// (Alertes.kt) le lit dans les préférences de l'appli et s'occupe du reste, appli fermée. Seulement dans l'APK : une
// page web ne peut pas réveiller un téléphone.
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_idees.dart';
import 'heures.dart';
import 'models.dart';
import 'themes.dart';
import 'ui.dart';
import 'widget.dart';

/// Ce qu'il y a à annoncer un jour donné : chaque ligne encore à faire, à son heure de début. Une journée entière, un
/// retard ou ce qui attend son heure n'en ont pas. `h` : l'instant, `f` : celui où la notification s'efface d'elle-même
/// (0 : jamais), `t` son nom, `d` son sujet, `i` son icône.
///
/// Elle tient jusqu'à ce que la suite commence ; un rappel, tant qu'il n'est pas coché ou balayé.
List<Map<String, dynamic>> alertesDuJour(List<Ligne> journee, DateTime jour, Iterable<Task> taches) {
  int instant(int m) => DateTime(jour.year, jour.month, jour.day, 0, m).millisecondsSinceEpoch;
  final heures = [for (final x in journee) if (x.placee && x.sorte != Sorte.rappel) x.debut!];
  int fin(Ligne x) {
    final suite = [for (final h in heures) if (h > x.debut!) h];
    return max(x.fin, suite.isEmpty ? 24 * 60 : suite.reduce(min));
  }

  return [
    for (final x in journee)
      if (x.placee && !x.faite)
        {
          'k': '${ymd(jour)}|${x.cle}|${x.debut}',
          'h': instant(x.debut!),
          'f': x.sorte == Sorte.rappel ? 0 : instant(fin(x)),
          't': sansEmoji(x.tache == null ? x.nom : titreDuJour(x.tache!, jour, taches)),
          'd': x.tache?.themeDit(jour) ?? x.detail,
          'i': x.sujet,
        },
  ];
}

/// Ce que le téléphone laisse faire à Bim.
class Alertes extends ChangeNotifier {
  static const _canal = MethodChannel('bim/alertes');

  /// Connu seulement dans l'APK. [notifs] : Bim peut prévenir ; [partout] : même en « Ne pas déranger ».
  bool connu = false, notifs = true, partout = true;
  bool tu = false; // il a fermé le rappel en haut de Today

  bool get manque => connu && (!notifs || !partout);

  /// Au démarrage et à chaque retour dans l'appli : un accès vient peut-être d'être donné dans les réglages.
  Future<void> lire() async {
    if (kIsWeb) return;
    try {
      final e = await _canal.invokeMethod<Map>('etat');
      if (e == null) return;
      final p = await SharedPreferences.getInstance();
      notifs = e['notifs'] == true;
      partout = e['partout'] == true;
      tu = p.getBool('alertesTu') ?? false;
      connu = true;
      notifyListeners();
      // La question d'Android, une seule fois ; ensuite, c'est le bouton « Autoriser ».
      if (!notifs && p.getBool('alertesDemande') != true) {
        await p.setBool('alertesDemande', true);
        await _canal.invokeMethod('demander');
      }
    } catch (_) {
      // Pas sur Android : rien à prévenir.
    }
  }

  Future<void> autoriser() => _dire('autoriser');
  Future<void> essayer() => _dire('essayer');

  Future<void> _dire(String quoi) async {
    try {
      await _canal.invokeMethod(quoi);
    } catch (_) {}
  }

  Future<void> taire() async {
    tu = true;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('alertesTu', true);
  }
}

final alertes = Alertes();

/// Ce qu'il manque pour que Bim prévienne toujours, en une phrase.
String _dit() => alertes.notifs
    ? 'Pour te prévenir même en « Ne pas déranger »'
    : 'Bim ne peut pas te prévenir à l\'heure des tâches';

/// En haut de Today tant que le téléphone bloque Bim. Une croix la retire : le même bouton est dans les réglages.
class AlertesBande extends StatelessWidget {
  const AlertesBande({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: alertes,
      builder: (context, _) {
        if (!alertes.manque || alertes.tu) return const SizedBox.shrink();
        final p = Pal.of(context);
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          padding: const EdgeInsets.only(left: 14),
          decoration: BoxDecoration(
            color: Color.alphaBlend(p.accent.withValues(alpha: .1), p.card),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            Icon(Icons.notifications_active_rounded, size: 22, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(_dit(),
                    style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w600, color: p.ink)),
              ),
            ),
            TextButton(
                onPressed: alertes.autoriser,
                child: const Text('Autoriser', style: TextStyle(fontWeight: FontWeight.w800))),
            IconButton(
                tooltip: 'Fermer',
                onPressed: alertes.taire,
                icon: Icon(Icons.close_rounded, size: 20, color: p.sub)),
          ]),
        );
      });
}

/// Dans les réglages : ce qui est permis, et de quoi l'essayer téléphone en silencieux, écran éteint.
class AlertesReglages extends StatelessWidget {
  const AlertesReglages({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: alertes,
      builder: (context, _) {
        final p = Pal.of(context);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(alertes.manque ? Icons.notifications_off_rounded : Icons.check_circle_rounded,
                size: 22, color: alertes.manque ? prioColors[0] : const Color(0xFF16A34A)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  alertes.manque
                      ? _dit()
                      : 'À l\'heure de chaque tâche, même en silencieux et en « Ne pas déranger »',
                  style: TextStyle(fontSize: 15, height: 1.3, color: p.ink)),
            ),
            if (alertes.manque)
              TextButton(
                  onPressed: alertes.autoriser,
                  child: const Text('Autoriser', style: TextStyle(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: () {
                alertes.essayer();
                ScaffoldMessenger.maybeOf(context)
                  ?..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Verrouille ton téléphone : dans 10 secondes, Bim te prévient')));
              },
              icon: const Icon(Icons.notifications_active_rounded),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              label: const Text('Essayer dans 10 secondes', style: TextStyle(fontWeight: FontWeight.w800))),
        ]);
      });
}
