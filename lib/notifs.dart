// Notifications des rappels : posées par Android lui-même, à l'heure dite, même si Bim est
// fermée. Rien côté serveur, rien à payer — mais seulement dans l'appli installée (l'APK) :
// sur la page web, les fonctions d'ici ne font rien.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'types.dart';

final _plugin = FlutterLocalNotificationsPlugin();
bool _ready = false;

bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'rappels',
    'Rappels',
    channelDescription: 'Les rappels de Bim, à l\'heure prévue.',
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
  ),
);

/// Prépare le canal de notification et demande les droits une seule fois.
Future<void> initNotifs() async {
  if (_ready || !_android) return;
  tzdata.initializeTimeZones();
  // Marouane vit à Paris : heure d'été et d'hiver suivies sans rien demander au téléphone.
  tz.setLocalLocation(tz.getLocation('Europe/Paris'));
  await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  final a = _plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await a?.requestNotificationsPermission();
  // Sans ce droit, Android peut décaler le rappel de plusieurs minutes.
  await a?.requestExactAlarmsPermission();
  _ready = true;
}

/// Un identifiant stable et positif, pour reposer le même rappel sans le dupliquer.
int _idOf(String id) => id.hashCode & 0x3fffffff;

/// Repose toutes les notifications : les rappels à venir des 60 prochains jours, et pour un
/// rappel qui revient, chacun de ses passages sur cette période.
/// Appelée à chaque fois que les rappels changent — on efface tout et on repose, c'est la
/// seule façon sûre de ne pas garder une notification pour un rappel effacé.
Future<void> syncNotifs(List<Map<String, dynamic>> reminders) async {
  if (!_android) return;
  await initNotifs();
  await _plugin.cancelAll();
  final now = tz.TZDateTime.now(tz.local);
  final until = now.add(const Duration(days: 60));
  for (final e in reminders) {
    final day = '${e['date'] ?? ''}';
    if (e['deleted'] == true || e['done'] == true || day.length != 10) continue;
    final label = '${e['label'] ?? ''}'.trim();
    if (label.isEmpty) continue;
    final start = (e['start'] as num?)?.toInt() ?? 0;
    final genre = genreOf(e).$1;
    final title = e['genre'] == null ? 'Rappel' : 'Rappel · $genre';
    // Un rappel qui revient sonne à chacun de ses passages, pas seulement au prochain : sa
    // date, puis les jours suivants où il tombe. Une seule fois sinon.
    final first = dateOf(day);
    final repeats = '${e['repeat'] ?? ''}'.isNotEmpty;
    var n = 0;
    for (var i = 0; i <= (repeats ? 60 : 0); i++) {
      final d = DateTime(first.year, first.month, first.day + i);
      if (i > 0 && !reminderOccursOn(e, d)) continue;
      final when =
          tz.TZDateTime(tz.local, d.year, d.month, d.day).add(Duration(minutes: start));
      if (when.isAfter(until)) break;
      if (when.isBefore(now)) continue;
      try {
        await _plugin.zonedSchedule(
          _idOf(n == 0 ? '${e['id']}' : '${e['id']}#$n'),
          title,
          label,
          when,
          _details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      } catch (_) {
        // Droit d'alarme exacte refusé : on laisse tomber ce rappel plutôt que de planter.
      }
      n++;
    }
  }
}
