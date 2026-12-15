import 'package:web/web.dart' as web;

/// Retire le fragment (#relier=…) de l'adresse affichée, sans recharger la page.
/// L'état d'historique est gardé tel quel : Flutter y range le sien.
void clearUrlFragment() {
  final h = web.window.history, l = web.window.location;
  h.replaceState(h.state, '', '${l.pathname}${l.search}');
}

/// Recharge toute la page (bouton du logo).
void reloadPage() => web.window.location.reload();

/// Quand le navigateur refuse l'accès direct au presse-papiers (page intégrée, vieux
/// navigateur), l'ancienne méthode : une zone de texte hors champ, sélectionnée puis copiée.
bool copyFallback(String text) {
  final ta = web.document.createElement('textarea') as web.HTMLTextAreaElement
    ..value = text
    ..style.cssText = 'position:fixed;top:0;left:0;opacity:0';
  web.document.body?.appendChild(ta);
  ta.select();
  var ok = false;
  try {
    ok = web.document.execCommand('copy');
  } catch (_) {}
  ta.remove();
  return ok;
}
