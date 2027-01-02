// Bim se met à jour depuis le téléphone : repérer une version plus récente, le dire une fois, et la poser d'un appui.
import 'dart:convert';

import 'package:bim/mise_a_jour.dart';
import 'package:bim/store.dart';
import 'package:bim/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const canal = MethodChannel('bim/version');
const apk = 'https://github.com/okhamfriction-png/bim/releases/download/v2.44/bim.apk';

Map<String, dynamic> publiee({String tag = 'v2.44', String? digest = 'sha256:abc123'}) => {
      'tag_name': tag,
      'body': '\nLa musique se règle au doigt.\n\n- Un détail.\n',
      'assets': [
        {'name': 'autre.txt', 'digest': 'sha256:non', 'browser_download_url': 'https://exemple.test/autre.txt'},
        {'name': 'bim.apk', 'digest': digest, 'browser_download_url': apk},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messager = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> dits;
  late bool permis;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dits = [];
    permis = true;
    store.token = '';
    messager.setMockMethodCallHandler(canal, (m) async {
      if (m.method == 'installee') return '2.43.0';
      if (m.method == 'permis') return permis;
      dits.add(m);
      return null;
    });
    miseAJour
      ..installee = null
      ..prete = null
      ..etape = Etape.rien
      ..souci = null
      ..tue = false;
  });
  tearDown(() => messager.setMockMethodCallHandler(canal, null));

  /// GitHub répond [j].
  Future<T> avec<T>(Map<String, dynamic> j, Future<T> Function() faire) => http.runWithClient(
      faire, () => MockClient((r) async => http.Response.bytes(utf8.encode(jsonEncode(j)), 200)));

  /// Android dit quelque chose à l'appli.
  Future<void> android(String quoi, [Object? valeur]) => messager.handlePlatformMessage(
      canal.name, canal.codec.encodeMethodCall(MethodCall(quoi, valeur)), (_) {});

  Future<void> ouvrir(WidgetTester tester, {Widget? corps, double width = 360}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [corps ?? const MiseAJourBande()]))));
  }

  group('quelle version', () {
    test('le numéro, la première phrase des notes, l\'APK et son empreinte', () {
      final v = Version.lire(publiee())!;
      expect([v.numero, v.quoi, v.url, v.sha], ['2.44', 'La musique se règle au doigt.', apk, 'abc123']);
    });
    test('sans empreinte, sans APK ou avec un numéro bizarre : rien à poser', () {
      expect(Version.lire(publiee(digest: null)), isNull);
      expect(Version.lire({...publiee(), 'assets': []}), isNull);
      expect(Version.lire(publiee(tag: 'essai')), isNull);
      expect(Version.lire({}), isNull);
    });
    test('plus récente : les nombres, pas les lettres', () {
      bool mieux(String a, String b) => Version(a, '', '', '').depasse(b);
      expect([mieux('2.44', '2.43.0'), mieux('2.10', '2.9.0'), mieux('2.31.1', '2.31.0'), mieux('3.0', '2.99.0')],
          everyElement(isTrue));
      expect([mieux('2.43', '2.43.0'), mieux('2.9', '2.10.0'), mieux('2.43', '2.43.1')], everyElement(isFalse));
    });
  });

  test('appli fermée : une notification par version, pas une de plus', () async {
    await avec(publiee(), () => miseAJour.chercher(fond: true));
    await avec(publiee(), () => miseAJour.chercher(fond: true));
    expect([for (final m in dits) m.method], ['prevenir']);
    expect(dits.single.arguments, {'version': '2.44', 'quoi': 'La musique se règle au doigt.'});
    await avec(publiee(tag: 'v2.45'), () => miseAJour.chercher(fond: true));
    expect(dits.length, 2);
  });

  test('déjà vue dans l\'appli, ou déjà à jour : pas de notification', () async {
    await avec(publiee(), miseAJour.chercher);
    await avec(publiee(), () => miseAJour.chercher(fond: true));
    await avec(publiee(tag: 'v2.43'), () => miseAJour.chercher(fond: true));
    expect(dits, isEmpty);
    expect(miseAJour.prete, isNull);
  });

  test('trop de demandes anonymes sur ce réseau : une seconde fois, avec l\'accès aux données', () async {
    store.token = 'jeton-essai';
    final acces = <String?>[];
    final client = MockClient((r) async {
      acces.add(r.headers['Authorization']);
      return acces.length == 1 ? http.Response('', 403) : http.Response.bytes(utf8.encode(jsonEncode(publiee())), 200);
    });
    expect(await http.runWithClient(miseAJour.chercher, () => client), isTrue);
    expect(acces, [null, 'Bearer jeton-essai']);
    expect(miseAJour.prete?.numero, '2.44');
  });

  for (final width in [320.0, 640.0]) {
    testWidgets('un appui télécharge, puis installe, à $width px', (tester) async {
      await ouvrir(tester, width: width);
      expect(find.text('Mettre à jour'), findsNothing); // rien à dire tant qu'on ne sait pas
      await avec(publiee(), miseAJour.chercher);
      await tester.pump();
      expect(find.text('Bim 2.44 est prête'), findsOneWidget);
      expect(find.text('La musique se règle au doigt.'), findsOneWidget);
      await tester.tap(find.text('Mettre à jour'));
      await tester.pump();
      expect(dits.single.method, 'installer');
      expect(dits.single.arguments, {'version': '2.44', 'url': apk, 'sha': 'abc123'});
      await android('avance', 45);
      await tester.pump();
      expect(find.text('45 %'), findsOneWidget);
      expect(find.byTooltip('Fermer'), findsNothing); // on ne ferme pas ce qui est en cours
      await android('pose');
      await tester.pump();
      expect(find.text('Bim 2.44 s\'installe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('la première fois : l\'accord d\'Android expliqué, puis ça repart au retour', (tester) async {
    permis = false;
    await ouvrir(tester);
    await avec(publiee(), miseAJour.chercher);
    await tester.pump();
    await tester.tap(find.text('Mettre à jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(dits, isEmpty);
    await tester.tap(find.text('Mettre à jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ouvrir le réglage'));
    await tester.pumpAndSettle();
    expect([for (final m in dits) m.method], ['autoriser']);
    permis = true;
    // Android rouvre Bim et la ramène devant en même temps : une seule reprise.
    await avec(publiee(), () => Future.wait([miseAJour.revenir(), miseAJour.revenir()]));
    expect([for (final m in dits) m.method], ['autoriser', 'installer']);
    miseAJour.etape = Etape.rien;
    await avec(publiee(), miseAJour.revenir);
    expect(dits.length, 2); // ouvrir Bim plus tard ne relance rien
  });

  testWidgets('revenu sans avoir donné l\'accord : rien ne part, le bouton est toujours là', (tester) async {
    permis = false;
    await ouvrir(tester);
    await avec(publiee(), miseAJour.chercher);
    await miseAJour.installer(() async => true);
    await avec(publiee(), miseAJour.revenir);
    await tester.pump();
    expect([for (final m in dits) m.method], ['autoriser']);
    expect(find.text('Mettre à jour'), findsOneWidget);
  });

  testWidgets('un échec se dit, et se réessaie ; un refus de sa part n\'en est pas un', (tester) async {
    await ouvrir(tester);
    await avec(publiee(), miseAJour.chercher);
    await miseAJour.poser();
    await android('rate', 'reseau');
    await tester.pump();
    expect(find.textContaining('Le téléchargement s\'est arrêté'), findsOneWidget);
    expect(find.text('La prendre par le navigateur'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect([for (final m in dits) m.method], ['installer', 'installer']);
    await android('rate', 'annule');
    await tester.pump();
    expect(find.text('Mettre à jour'), findsOneWidget);
    expect(find.text('La prendre par le navigateur'), findsNothing);
  });

  testWidgets('la croix retire le bandeau de cette version ; les réglages la gardent', (tester) async {
    await ouvrir(tester);
    await avec(publiee(), miseAJour.chercher);
    await tester.pump();
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump();
    expect(find.text('Mettre à jour'), findsNothing);
    await avec(publiee(), miseAJour.chercher);
    await tester.pump();
    expect(find.text('Mettre à jour'), findsNothing);
    await ouvrir(tester, corps: const MiseAJourReglages());
    expect(find.text('Mettre à jour'), findsOneWidget);
    await ouvrir(tester);
    await avec(publiee(tag: 'v2.45'), miseAJour.chercher);
    await tester.pump();
    expect(find.text('Bim 2.45 est prête'), findsOneWidget); // la suivante se redit
  });

  testWidgets('dans les réglages : la version du téléphone, et « Chercher » répond toujours', (tester) async {
    await avec(publiee(tag: 'v2.43'), miseAJour.chercher);
    await ouvrir(tester, corps: const MiseAJourReglages());
    expect(find.text('Bim 2.43'), findsOneWidget);
    await http.runWithClient(() async {
      await tester.tap(find.text('Chercher'));
      await tester.pumpAndSettle();
    }, () => MockClient((r) async => http.Response('', 500)));
    expect(find.text('Pas de réponse, réessaie plus tard'), findsOneWidget);
    await avec(publiee(tag: 'v2.43'), () async {
      await tester.tap(find.text('Chercher'));
      await tester.pumpAndSettle();
    });
    expect(find.text('Tu as la dernière version'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('la section Version est dans les réglages', (tester) async {
    await avec(publiee(tag: 'v2.43'), miseAJour.chercher);
    await ouvrir(tester, corps: const Expanded(child: SingleChildScrollView(child: SyncSheet())));
    expect(find.text('VERSION'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
