// Notifications des rappels : posées par Android lui-même, à l'heure dite, même si Bim est
// fermée. Rien côté serveur, rien à payer — mais seulement dans l'appli installée (l'APK) :
// sur la page web, les fonctions d'ici ne font rien.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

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

/// Repose toutes les notifications : les rappels à venir des 60 prochains jours.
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
    if (e['deleted'] == true || e['done'] == true || day.isEmpty) continue;
    final label = '${e['label'] ?? ''}'.trim();
    if (label.isEmpty) continue;
    final p = day.split('-');
    if (p.length != 3) continue;
    final start = (e['start'] as num?)?.toInt() ?? 0;
    final when = tz.TZDateTime(tz.local, int.parse(p[0]), int.parse(p[1]), int.parse(p[2]))
        .add(Duration(minutes: start));
    if (when.isBefore(now) || when.isAfter(until)) continue;
    try {
      await _plugin.zonedSchedule(
        _idOf('${e['id']}'),
        'Rappel',
        label,
        when,
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      // Droit d'alarme exacte refusé : on laisse tomber ce rappel plutôt que de planter.
    }
  }
}
