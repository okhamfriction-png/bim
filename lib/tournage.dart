import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter/material.dart';

const _titres = {
  'COLD OPEN',
  'HOOK',
  'LE CHAT DANS LE FOUR',
  'ET',
  'MAIS',
  'DONC',
  'MAIS / DONC',
  'TRANSMISSION',
  'RÉSOLUTION',
  'SIGNATURE',
  'JEU THÉÂTRAL',
  "TEXTE À L'ÉCRAN",
  'ACCROCHE',
  'CORPS',
  'CHUTE',
};

List<(String, String)> tempsTournage(String texte) {
  final blocs = <(String, String)>[];
  var nom = 'Script';
  final lignes = <String>[];
  void ajouter() {
    final t = lignes.join('\n').trim();
    if (t.isNotEmpty) blocs.add((nom, t));
    lignes.clear();
  }

  for (final ligne in texte.split('\n')) {
    final titre = ligne.trim();
    if (_titres.contains(titre) &&
        (lignes.isEmpty || lignes.last.trim().isEmpty)) {
      ajouter();
      nom = titre;
    } else {
      lignes.add(ligne);
    }
  }
  ajouter();
  return blocs;
}

class TrameCamera extends StatelessWidget {
  final String texte;
  final bool grand;
  const TrameCamera(this.texte, {super.key, this.grand = false});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (nom, t) in tempsTournage(texte))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nom,
                style: TextStyle(
                  fontSize: grand ? 17 : 13,
                  fontWeight: FontWeight.bold,
                  color: grand
                      ? switch (nom) {
                          'MAIS' => const Color(0xffffad95),
                          'DONC' || 'RÉSOLUTION' => const Color(0xff77e4b7),
                          _ => const Color(0xff95caff),
                        }
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                t,
                style: TextStyle(
                  fontSize: grand ? 26 : 16,
                  height: 1.35,
                  color: grand ? Colors.white : null,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

Future<void> ouvrirCamera(
  BuildContext context,
  String titre,
  String texte,
) async {
  final route = Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: const Color(0xff10131a),
        appBar: AppBar(
          backgroundColor: const Color(0xff171d29),
          foregroundColor: Colors.white,
          title: Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
            child: TrameCamera(texte, grand: true),
          ),
        ),
      ),
    ),
  );

  var acquis = false;
  try {
    try {
      if (!await WakelockPlus.enabled) {
        await WakelockPlus.enable();
        acquis = true;
      }
    } catch (_) {
      /* La lecture reste possible sans verrouillage. */
    }
    await route;
  } finally {
    if (acquis) {
      try {
        await WakelockPlus.disable();
      } catch (_) {}
    }
  }
}
