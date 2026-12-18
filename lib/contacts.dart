// Un numéro pris dans ses contacts, d'un appui : Android ouvre son carnet, il choisit, et seul
// ce contact-là revient (pas besoin d'accéder à tout le carnet). Ailleurs, on l'écrit à la main.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'types.dart';

const _contacts = MethodChannel('bim/contacts');

bool get canPickContact => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Le contact choisi, ou null s'il a renoncé.
Future<({String name, String tel})?> pickContact() async {
  try {
    final r = await _contacts.invokeMapMethod<String, dynamic>('pick');
    final tel = '${r?['tel'] ?? ''}'.trim();
    if (tel.isEmpty) return null;
    return (name: '${r?['name'] ?? ''}'.trim(), tel: tel);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

Future<void> callNumber(String tel) => launchUrl(telUri(tel));
Future<void> openPlace(String place) => launchUrl(mapsUri(place), mode: LaunchMode.externalApplication);
Future<void> goTo(String place) => launchUrl(routeUri(place), mode: LaunchMode.externalApplication);
