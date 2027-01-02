// Bim se met à jour toute seule, sans passer par GitHub : la dernière version se lit sur la page publique des versions,
// un appui la télécharge et la pose (MiseAJour.kt). Appli fermée, une petite notification la signale, une fois par
// version. Seulement dans l'APK : sur le web, Bim est toujours à jour.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'store.dart';
import 'ui.dart';

const _ou = String.fromEnvironment('BIM_VERSIONS',
    defaultValue: 'https://api.github.com/repos/okhamfriction-png/bim/releases/latest');

/// Une version publiée : son numéro (« 2.44 »), ce qu'elle apporte en une phrase, son APK et l'empreinte de celui-ci.
class Version {
  final String numero, quoi, url, sha;
  const Version(this.numero, this.quoi, this.url, this.sha);

  /// Ce que dit GitHub de la dernière version. Rien si l'APK ou son empreinte manque : on ne pose que ce qu'on vérifie.
  static Version? lire(Map<String, dynamic> j) {
    final numero = '${j['tag_name'] ?? ''}'.replaceFirst('v', '');
    final apk = [
      for (final a in (j['assets'] as List? ?? const []))
        if (a is Map && a['name'] == 'bim.apk') a
    ].firstOrNull;
    final sha = '${apk?['digest'] ?? ''}';
    if (!RegExp(r'^\d+(\.\d+)*$').hasMatch(numero) || !sha.startsWith('sha256:')) return null;
    final quoi = '${j['body'] ?? ''}'.split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return Version(numero, quoi, '${apk!['browser_download_url']}', sha.substring(7));
  }

  /// Plus récente que celle du téléphone ? 2.44 vaut 2.44.0, et 2.9 vient avant 2.10.
  bool depasse(String installee) {
    List<int> n(String v) => [for (final x in v.split('.')) int.tryParse(x) ?? 0];
    final a = n(numero), b = n(installee);
    for (var i = 0; i < 4; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}

enum Etape { rien, telecharge, pose }

class MiseAJour extends ChangeNotifier {
  static const _canal = MethodChannel('bim/version');

  String? installee; // connue seulement dans l'APK
  Version? prete; // plus récente que celle du téléphone
  Etape etape = Etape.rien;
  int pct = 0;
  String? souci; // pourquoi ça n'a pas abouti
  bool tue = false; // il a fermé le bandeau de cette version
  bool cherche = false;

  MiseAJour() {
    if (!kIsWeb) _canal.setMethodCallHandler(_entendre);
  }

  /// Regarde s'il y a mieux. [fond] : appli fermée, c'est à la notification de le dire. Faux si on n'a pas pu savoir.
  Future<bool> chercher({bool fond = false}) async {
    if (kIsWeb || cherche || etape != Etape.rien) return true;
    try {
      installee ??= await _canal.invokeMethod<String>('installee');
    } catch (_) {
      return true; // pas sur Android
    }
    if (installee == null) return true;
    cherche = true;
    notifyListeners();
    try {
      final r = await _demander();
      if (r.statusCode != 200) return false;
      final v = Version.lire(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
      final p = await SharedPreferences.getInstance();
      prete = v != null && v.depasse(installee!) ? v : null;
      tue = prete != null && p.getString('versionTue') == prete!.numero;
      // Dite une fois, à l'écran ou par la notification : elle ne se répète pas.
      if (prete != null && p.getString('versionDite') != prete!.numero) {
        await p.setString('versionDite', prete!.numero);
        if (fond) await _canal.invokeMethod('prevenir', {'version': prete!.numero, 'quoi': prete!.quoi});
      }
      return true;
    } catch (_) {
      return false; // pas de réseau : la prochaine fois
    } finally {
      cherche = false;
      notifyListeners();
    }
  }

  /// GitHub compte les demandes anonymes par adresse, et un opérateur mobile en partage une entre beaucoup de monde :
  /// refusé, on redemande avec l'accès qui sert déjà aux données.
  Future<http.Response> _demander() async {
    final u = Uri.parse(_ou);
    final r = await http.get(u).timeout(const Duration(seconds: 15));
    if (r.statusCode != 403 && r.statusCode != 429 || store.token.isEmpty || u.host != 'api.github.com') return r;
    return http.get(u, headers: {'Authorization': 'Bearer ${store.token}'}).timeout(const Duration(seconds: 15));
  }

  /// À l'ouverture et à chaque retour : cherche, et reprend s'il vient de donner son accord dans les réglages (Android
  /// ferme parfois Bim en l'enregistrant).
  Future<void> revenir() => _retour ??= _revenir().whenComplete(() => _retour = null);
  Future<void>? _retour;

  Future<void> _revenir() async {
    if (kIsWeb) return;
    await chercher();
    final p = await SharedPreferences.getInstance();
    final depuis = p.getInt('versionAccord');
    if (depuis == null) return;
    await p.remove('versionAccord');
    final recent = DateTime.now().millisecondsSinceEpoch - depuis < 10 * 60000;
    if (recent && prete != null && await _permis()) await poser();
  }

  Future<bool> _permis() async => await _canal.invokeMethod<bool>('permis') ?? false;

  /// « Mettre à jour ». La première fois, [demander] explique le réglage d'Android, puis on y va.
  Future<void> installer(Future<bool> Function() demander) async {
    if (prete == null || etape != Etape.rien) return;
    if (await _permis()) return poser();
    if (!await demander()) return;
    final p = await SharedPreferences.getInstance();
    await p.setInt('versionAccord', DateTime.now().millisecondsSinceEpoch);
    await _canal.invokeMethod('autoriser');
  }

  Future<void> poser() async {
    final v = prete;
    if (v == null || etape != Etape.rien) return;
    etape = Etape.telecharge;
    pct = 0;
    souci = null;
    tue = false;
    notifyListeners();
    await _canal.invokeMethod('installer', {'version': v.numero, 'url': v.url, 'sha': v.sha});
  }

  /// Ce qu'Android dit pendant ce temps.
  Future<void> _entendre(MethodCall m) async {
    switch (m.method) {
      case 'avance':
        pct = m.arguments as int;
      case 'pose':
        etape = Etape.pose;
      case 'confirmer': // l'écran d'Android est devant
        etape = Etape.rien;
      case 'rate':
        etape = Etape.rien;
        souci = switch (m.arguments) {
          'annule' => null, // c'est lui qui a dit non
          'reseau' => 'Le téléchargement s\'est arrêté. Vérifie ta connexion.',
          'place' => 'Il n\'y a plus assez de place sur ton téléphone.',
          'abime' => 'Le fichier est arrivé abîmé, rien n\'a été installé.',
          _ => 'Android a refusé l\'installation.',
        };
    }
    notifyListeners();
  }

  Future<void> taire() async {
    tue = true;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('versionTue', prete?.numero ?? '');
  }
}

final miseAJour = MiseAJour();

/// La première fois, Android veut que Bim ait le droit d'installer : on dit ce qu'il y a à cocher avant d'y envoyer.
Future<bool> _accord(BuildContext context) async =>
    await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Une seule fois'),
              content: const Text('Android doit laisser Bim s\'installer elle-même. '
                  'Active « Autoriser cette source », puis reviens : la mise à jour démarre toute seule.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Ouvrir le réglage')),
              ],
            )) ??
    false;

/// Le bouton, ou où on en est. Après un échec, l'APK reste à portée par le navigateur.
Widget _action(BuildContext context) {
  final m = miseAJour, p = Pal.of(context);
  if (m.etape != Etape.rien) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: m.etape == Etape.telecharge
          ? Text('${m.pct} %',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                  fontFeatures: const [FontFeature.tabularFigures()]))
          : SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.accent)),
    );
  }
  return FilledButton(
    onPressed: () => m.installer(() => _accord(context)),
    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14)),
    child: Text(m.souci == null ? 'Mettre à jour' : 'Réessayer', style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}

/// Ce qui se passe, en deux lignes : la version, puis ce qu'elle apporte ou ce qui coince.
Widget _dit(BuildContext context) {
  final m = miseAJour, p = Pal.of(context);
  final (titre, detail) = switch (m.etape) {
    Etape.telecharge => ('Bim ${m.prete?.numero} arrive', ''),
    Etape.pose => ('Bim ${m.prete?.numero} s\'installe', 'Bim se ferme un instant. Ne touche à rien.'),
    _ => ('Bim ${m.prete?.numero} est prête', m.souci ?? m.prete?.quoi ?? ''),
  };
  return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
    Text(titre, style: TextStyle(fontSize: 15, height: 1.25, fontWeight: FontWeight.w800, color: p.ink)),
    if (detail.isNotEmpty)
      Text(detail,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, height: 1.3, color: m.souci != null && m.etape == Etape.rien ? prioColors[0] : p.sub)),
    if (m.etape == Etape.telecharge)
      Padding(
        padding: const EdgeInsets.only(top: 7, bottom: 2),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
                value: m.pct / 100, minHeight: 5, color: p.accent, backgroundColor: p.line)),
      ),
    if (m.souci != null && m.etape == Etape.rien)
      GestureDetector(
        onTap: () => launchUrl(Uri.parse(m.prete!.url), mode: LaunchMode.externalApplication),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('La prendre par le navigateur',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: p.ink, decoration: TextDecoration.underline)),
        ),
      ),
  ]);
}

/// L'icône, ce qui se passe, et le bouton : au bout de la ligne s'il y a la place, dessous sur un téléphone.
Widget _ligne(BuildContext context, Widget? croix) => LayoutBuilder(builder: (context, place) {
      final repos = miseAJour.etape == Etape.rien, dessous = repos && place.maxWidth < 480;
      return Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Icon(Icons.system_update_rounded, size: 22, color: Pal.of(context).accent),
          const SizedBox(width: 10),
          Expanded(child: _dit(context)),
          if (!dessous) ...[const SizedBox(width: 8), _action(context)],
          ?croix,
        ]),
        if (dessous) Padding(padding: const EdgeInsets.only(right: 8), child: _action(context)),
      ]);
    });

/// En haut de Bim, quelle que soit la vue, tant qu'une version attend. Une croix la retire : le même bouton est dans les
/// réglages.
class MiseAJourBande extends StatelessWidget {
  const MiseAJourBande({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: miseAJour,
      builder: (context, _) {
        final m = miseAJour, p = Pal.of(context);
        if (m.prete == null || m.tue) return const SizedBox.shrink();
        return Container(
          key: const ValueKey('mise-a-jour'),
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          padding: const EdgeInsets.fromLTRB(14, 9, 4, 9),
          decoration: BoxDecoration(
            color: Color.alphaBlend(p.accent.withValues(alpha: .1), p.card),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _ligne(
              context,
              m.etape != Etape.rien
                  ? null
                  : IconButton(
                      tooltip: 'Fermer',
                      visualDensity: VisualDensity.compact,
                      onPressed: m.taire,
                      icon: Icon(Icons.close_rounded, size: 20, color: p.sub))),
        );
      });
}

/// Dans les réglages : la version du téléphone, et de quoi en chercher une autre.
class MiseAJourReglages extends StatelessWidget {
  const MiseAJourReglages({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: miseAJour,
      builder: (context, _) {
        final m = miseAJour, p = Pal.of(context);
        if (m.prete != null) return _ligne(context, null);
        final ici = (m.installee ?? '').replaceFirst(RegExp(r'\.0$'), '');
        return Row(children: [
          const Icon(Icons.check_circle_rounded, size: 22, color: Color(0xFF16A34A)),
          const SizedBox(width: 10),
          Expanded(child: Text('Bim $ici', style: TextStyle(fontSize: 15, color: p.ink))),
          TextButton(
              onPressed: m.cherche
                  ? null
                  : () async {
                      final dire = ScaffoldMessenger.maybeOf(context);
                      final su = await m.chercher();
                      if (m.prete != null) return; // la ligne le dit
                      dire
                        ?..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                            content: Text(su ? 'Tu as la dernière version' : 'Pas de réponse, réessaie plus tard')));
                    },
              child: Text(m.cherche ? 'Je cherche…' : 'Chercher', style: const TextStyle(fontWeight: FontWeight.w800))),
        ]);
      });
}
