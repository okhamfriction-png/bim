// Today à l'écran : la journée heure par heure. Un appui long déplace une ligne, une ligne d'agenda se
// coche comme une tâche, la barre dit les huit heures, et « Décaler » pousse tout le reste.
import 'dart:convert';

import 'package:bim/avenir.dart';
import 'package:bim/echanger.dart';
import 'package:bim/google.dart';
import 'package:bim/heures.dart';
import 'package:bim/huit.dart';
import 'package:bim/journee.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/tout.dart';
import 'package:bim/ui.dart' show hm;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ajout_test.dart' show realFonts;

final now = DateTime.now();
final today = ymd(now);
const jours = [1, 2, 3, 4, 5, 6, 7];

Task revient(String title, int? heure, {int duree = 60, String domain = 'Contenu'}) => Task(
    title: title,
    domain: domain,
    meta: {'type': 'video', 'repete': 'jours', 'jours': jours, 'depuis': '2026-01-01', 'heure': ?heure, 'duree': duree});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(realFonts);
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS; // pas de notifications Android ici
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
    store.schedule = Schedule();
  });

  void ecran(String nom, Future<void> Function(WidgetTester) corps, {double width = 411}) =>
      testWidgets(nom, (tester) async {
        tester.view.physicalSize = Size(width, 2600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ToutScreen())));
        await corps(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null; // à rendre avant la fin d'un essai d'écran
      });

  Future<void> montrer(WidgetTester tester, List<Task> taches, [List<Map<String, dynamic>> dates = const []]) async {
    store.tasks.addAll(taches);
    store.schedule.events.addAll([for (final d in dates) {'id': '${d['start']}', 'date': today, ...d}]);
    store.touch(taches.first);
    await tester.pumpAndSettle();
  }

  /// La ligne de Today (« À venir » montre les mêmes tâches demain).
  Finder ligne(String nom) => find.text(nom).first;

  /// Ses deux agendas de jours fériés, le même jour.
  void feries() {
    agendas.raw = [{'id': 'feries', 'nom': 'Jours fériés'}];
    agendas.events = [
      for (final t in ['Jour de l\'an', 'New Year\'s Day']) {'a': 'feries', 'd': today, 's': 0, 'e': 1440, 't': t, 'j': true, 'u': t},
    ];
    addTearDown(() {
      agendas.raw = [];
      agendas.events = [];
    });
  }

  test('une journée entière ne va pas sur le widget : rien à y faire', () async {
    feries();
    store.tasks.add(revient('Montage', 600));
    await store.feedWidget();
    final widget = jsonDecode((await SharedPreferences.getInstance()).getString('widget')!) as Map;
    expect([for (final l in widget['days'][today]['lines'] as List) l['l']], ['Montage']);
  });

  for (final width in [340.0, 411.0, 703.0]) {
    ecran('une journée entière se lit au-dessus de Today, jamais dans la liste ($width px)', (tester) async {
      feries();
      await montrer(tester, [revient('Montage', 600)]);
      final titre = tester.getRect(find.text('Today'));
      for (final nom in ['Jour de l\'an', 'New Year\'s Day']) {
        expect(find.text(nom), findsOneWidget);
        final r = tester.getRect(find.widgetWithText(JourEntier, nom));
        expect(r.bottom, lessThan(titre.top));
        expect(r.right, lessThanOrEqualTo(width - 14));
      }
      // Un appui ouvre sa fiche.
      await tester.tap(find.text('Jour de l\'an'));
      await tester.pumpAndSettle();
      expect(find.textContaining('toute la journée'), findsOneWidget);
      expect(find.text('Jours fériés'), findsOneWidget);
    }, width: width);
  }

  for (final width in [340.0, 411.0]) {
    ecran('la fiche d\'une date a sa corbeille : aujourd\'hui, ou toutes celles du même nom ($width px)', (tester) async {
      final demain = ymd(DateTime(now.year, now.month, now.day + 1));
      await montrer(tester, [revient('Montage', 600)], [
        {'start': 420, 'label': '☕ Réveil · départ 8 h'},
        {'id': 'demain', 'date': demain, 'start': 421, 'label': '☕ Réveil · départ 8 h 15'},
        {'id': 'hier', 'date': '2026-01-02', 'start': 422, 'label': '☕ Réveil · départ 8 h 15'},
      ]);
      Future<void> choisir(String quoi) async {
        await tester.tap(ligne('Réveil'));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(HeureSheet), matching: find.byTooltip('Supprimer')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(quoi));
        await tester.pumpAndSettle();
        expect(find.byType(HeureSheet), findsNothing);
      }

      List<String> noms(DateTime d) => [for (final x in store.journee(d)) x.nom];
      Set<Object?> partis() => {for (final e in store.schedule.events) if (e['retire'] == true) e['id']};
      await choisir('Pas aujourd\'hui');
      expect(noms(now), ['Montage']);
      expect(partis(), {'420'});
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(noms(now), contains('Réveil'));
      await choisir('Les 2 « Réveil » à venir');
      expect(partis(), {'420', 'demain'});
      // La copie du dépôt, plus ancienne, ne les ramène pas.
      store.mergeSchedule(Schedule(events: [
        for (final e in store.schedule.events) {...e}..remove('retire')..remove('at'),
      ]));
      expect(partis(), {'420', 'demain'});
    }, width: width);
  }

  const echanger = 'Échanger avec une autre tâche';
  for (final width in [340.0, 411.0, 703.0]) {
    ecran('échanger depuis une tâche ouverte : une autre prend sa place, et « Annuler » la rend ($width px)', (tester) async {
      final autre = now.weekday % 7 + 1;
      await montrer(tester, [
        revient('Impro de rue', 900),
        revient('Montage', 1200),
        revient('Maxime', null)..meta['jours'] = [autre],
        Task(title: 'Dossier', domain: 'Personnel'),
      ], [
        {'start': 1140, 'label': '🎭 Répétition'},
      ]);
      List<(String, int?)> lues() => [for (final x in store.journee(now)) (x.nom, x.debut)];
      await tester.tap(ligne('Impro de rue'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(echanger));
      await tester.pumpAndSettle();
      Finder dans(String nom) => find.descendant(of: find.byType(EchangeSheet), matching: find.text(nom));
      expect(dans('Remplacer par'), findsOneWidget);
      expect(dans('Répétition'), findsNothing);
      for (final nom in ['Maxime', 'Montage', 'Dossier']) {
        expect(tester.getRect(dans(nom)).right, lessThanOrEqualTo(width));
      }
      expect(dans('20 h'), findsOneWidget); // « Montage » a son heure : les deux s'échangent
      await tester.tap(dans('Maxime'));
      await tester.pumpAndSettle();
      expect(lues(), [('Maxime', 900), ('Répétition', 1140), ('Montage', 1200)]);
      expect(find.text('15 h : Maxime'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(lues(), [('Impro de rue', 900), ('Répétition', 1140), ('Montage', 1200)]);
    }, width: width);
  }

  ecran('échanger depuis la fiche d\'heure d\'une date ; un rendez-vous n\'a pas le bouton', (tester) async {
    await montrer(tester, [revient('Montage', 960)], [
      {'start': 840, 'label': 'Tri'},
      {'start': 1140, 'label': '🎭 Répétition'},
    ]);
    await tester.tap(ligne('Répétition'));
    await tester.pumpAndSettle();
    expect(find.byTooltip(echanger), findsNothing);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    await tester.tap(ligne('Tri'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(echanger));
    await tester.pumpAndSettle();
    expect(find.byType(HeureSheet), findsNothing);
    await tester.tap(find.descendant(of: find.byType(EchangeSheet), matching: find.text('Montage')));
    await tester.pumpAndSettle();
    expect([for (final x in store.journee(now)) (x.nom, x.debut)], [('Montage', 840), ('Tri', 960), ('Répétition', 1140)]);
  });

  ecran('poignée de durée, décalage et annulation', (tester) async {
    final a = revient('A',540), b = revient('B',600);
    await montrer(tester,[a,b]);
    expect(find.bySemanticsLabel(RegExp('libre, ajouter une tâche')), findsNothing);
    await tester.drag(find.bySemanticsLabel(RegExp('^Durée de ')).first, const Offset(0,56));
    await tester.pumpAndSettle();
    expect(store.journee().first.duree,120);
    expect(b.heures[today],660);
    expect(a.duree,60);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(store.journee().first.duree,60);
    expect(b.heures,isEmpty);
  });

  test('To do attend minuit, puis ne reprend que les tâches ouvertes', () {
    final t = Task(title: 'Dossier', domain: 'Personnel', pickedOn: today);
    final demain = DateTime(now.year,now.month,now.day+1);
    expect(Store.dansTodo(t,DateTime(now.year,now.month,now.day,23,59)),isFalse);
    expect(Store.dansTodo(t,demain),isTrue);
    t.pickedOn = ymd(demain);
    expect(Store.dansTodo(t,now),isFalse);
    t.pickedOn = today;
    t.status = 'done';
    expect(Store.dansTodo(t,demain),isFalse);
    debugDefaultTargetPlatformOverride = null;
  });

  ecran('une ligne dit son heure de début, et sa durée en italique près du nom, jamais son heure de fin', (tester) async {
    await montrer(tester, [revient('Montage', 9 * 60, duree: 90), revient('Sans heure', null)]);
    Finder dans(String mot) => find.descendant(of: find.byType(TaskLine), matching: find.text(mot));
    expect(dans('09:00'), findsOneWidget);
    expect(dans('1 h 30'), findsOneWidget);
    expect(tester.widget<Text>(dans('1 h 30')).style!.fontStyle, FontStyle.italic);
    expect(dans('10:30'), findsNothing);
    expect(dans('1 h'), findsNothing, reason: 'sans heure, elle ne promet pas de durée');
  });

  ecran('un appui long prend une tâche et la pose à une autre heure', (tester) async {
    final a = revient('Montage', 18 * 60), b = revient('Trame', 20 * 60);
    await montrer(tester, [a, b]);
    final g = await tester.startGesture(tester.getCenter(ligne('Montage')));
    await tester.pump(const Duration(milliseconds: 700));
    // Tenue sans bouger, elle vise encore son heure.
    expect(find.text('18:00'), findsWidgets);
    await g.moveTo(tester.getCenter(ligne('Trame')) + const Offset(0, 4));
    await tester.pump(const Duration(milliseconds: 50));
    await g.up();
    await tester.pumpAndSettle();
    // Celle qui était là passe après, ce jour-là seulement.
    expect((a.heures[today], a.heure, b.heures[today], b.heure), (20 * 60, 18 * 60, 21 * 60, 20 * 60));
    expect(find.text('20 h : Montage · Trame à 21 h'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect((a.heures.length, b.heures.length), (0, 0));
  });

  ecran('visée au milieu d\'une ligne déjà commencée, l\'étiquette dit l\'heure qu\'elle prendra', (tester) async {
    final a = revient('Montage', 18 * 60), b = revient('Trame', 20 * 60, duree: 120);
    await montrer(tester, [a, b]);
    final g = await tester.startGesture(tester.getCenter(ligne('Montage')));
    await tester.pump(const Duration(milliseconds: 700));
    await g.moveTo(tester.getBottomLeft(ligne('Trame')) + const Offset(100, -6));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('22:00'), findsWidgets);
    await g.up();
    await tester.pumpAndSettle();
    expect((a.heures[today], b.heures.length), (22 * 60, 0));
    expect(find.text('22 h : Montage'), findsOneWidget);
  });

  ecran('deux lignes déjà à la même heure : reposer l\'une suffit', (tester) async {
    final a = revient('Montage', 20 * 60), b = revient('Trame', 20 * 60);
    await montrer(tester, [a, b]);
    await tester.tap(find.text('20:00').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 20 h'));
    await tester.pumpAndSettle();
    expect([for (final x in store.journee()) x.debut]..sort(), [20 * 60, 21 * 60]);
  });

  ecran('sans heure, elle attend en tête, et ne compte pas encore', (tester) async {
    final a = revient('Compliment', null), b = revient('Montage', 23 * 60);
    await montrer(tester, [a, b]);
    expect(tester.getCenter(ligne('Compliment')).dy, lessThan(tester.getCenter(ligne('Montage')).dy));
    expect(find.text('1 h de travail'), findsWidgets);
    await tester.tap(find.byIcon(Icons.more_time_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('7 h').last);
    await tester.pump();
    await tester.tap(find.text('Mettre à 7 h'));
    await tester.pumpAndSettle();
    // Sans heure jusque-là, celle-ci devient son habitude.
    expect((a.heure, a.heures.length), (420, 0));
    expect(find.text('2 h de travail'), findsWidgets);
  });

  for (final width in [340.0, 411.0, 703.0]) {
    ecran('toutes les heures se voient d\'un coup, jusqu\'à la fin de la journée ($width px)', (tester) async {
      final a = revient('Montage', 8 * 60), b = revient('Trame', 21 * 60, duree: 90);
      await montrer(tester, [a, b]);
      await tester.tap(find.bySemanticsLabel(RegExp('^Durée de ')).first);
      await tester.pumpAndSettle();
      tester.view.physicalSize = Size(width, 860);
      await tester.pumpAndSettle();
      final grille = find.byType(HeureGrille), ecran = Offset.zero & Size(width, 860);
      Finder heure(int h) => find.descendant(of: grille, matching: find.text(hm(h)));
      for (var h = 6 * 60; h < 24 * 60; h += 30) {
        final r = tester.getRect(heure(h));
        expect(ecran.contains(r.topLeft) && ecran.contains(r.bottomRight), isTrue, reason: hm(h));
      }
      // Trois heures par rangée : 6 h, 9 h et 21 h se suivent de haut en bas.
      expect({for (final h in [6, 9, 21]) tester.getCenter(heure(h * 60)).dx.round()}.length, 1);
      final dits = find.bySemanticsLabel(RegExp('déjà pris'));
      expect(dits, findsNWidgets(3)); // 21 h, 21 h 30 et 22 h
      await tester.tap(heure(23 * 60 + 30));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mettre à 23 h 30'));
      await tester.pumpAndSettle();
      expect(a.heures[today], 23 * 60 + 30);
    }, width: width);
  }

  ecran('sur un petit écran, le bouton reste sous la main ; une heure au quart garde sa place', (tester) async {
    final a = revient('Montage', 8 * 60 + 15);
    await montrer(tester, [a]);
    await tester.tap(find.bySemanticsLabel(RegExp('^Durée de ')).first);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 520);
    await tester.pumpAndSettle();
    final quart = find.descendant(of: find.byType(HeureGrille), matching: find.text('8 h 15'));
    expect(quart, findsOneWidget);
    expect(tester.getRect(find.byType(FilledButton).last).bottom, lessThanOrEqualTo(520));
    await tester.tap(find.descendant(of: find.byType(HeureGrille), matching: find.text('9 h')));
    await tester.pumpAndSettle();
    expect(find.text('Mettre à 9 h'), findsOneWidget);
    await tester.tap(quart);
    await tester.pumpAndSettle();
    expect(find.text('Mettre à 8 h 15'), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
  });

  ecran('une ligne d\'agenda se coche et s\'en va, comme une tâche', (tester) async {
    await montrer(tester, [revient('Montage', 23 * 60)], [
      {'start': 22 * 60, 'label': '📖 Lecture · coucher à 22 h'}
    ]);
    expect(find.text('Lecture'), findsOneWidget);
    expect(find.text('coucher à 22 h'), findsOneWidget);
    await tester.tap(find.descendant(of: find.ancestor(of: find.text('Lecture'), matching: find.byType(LigneAgenda)), matching: find.byType(IconButton)).first);
    await tester.pumpAndSettle();
    expect(find.text('Lecture'), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Lecture'), findsOneWidget);
  });

  ecran('une ligne reste basse, et ne dit qu\'elle revient qu\'une fois ouverte', (tester) async {
    await montrer(tester, [revient('Montage', 22 * 60)], [
      {'start': 23 * 60, 'label': '📖 Lecture'}
    ]);
    final today = find.byWidgetPredicate((w) => w is TaskLine && w.apres != null);
    expect(tester.getSize(today).height, lessThanOrEqualTo(54));
    expect(tester.getSize(find.byType(LigneAgenda).first).height, lessThanOrEqualTo(54));
    expect(find.descendant(of: today, matching: find.byIcon(Icons.autorenew_rounded)), findsNothing);
    await tester.tap(find.descendant(of: today, matching: find.text('Montage')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: today, matching: find.text('Tous les jours')), findsOneWidget);
    // Un seul calendrier : celui de la ligne.
    expect(find.descendant(of: today, matching: find.byIcon(Icons.calendar_month_rounded)), findsOneWidget);
    // Un simple appui sur la poignée ouvre le réglage.
    await tester.tap(find.bySemanticsLabel(RegExp('^Durée de ')).first);
    await tester.pumpAndSettle();
    expect(find.byType(HeureSheet), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
  });

  for (final width in [340.0, 411.0]) {
    ecran('le calendrier au bout d\'un bloc fixe le met demain, cette fois-ci seulement ($width px)', (tester) async {
      final demain = DateTime(now.year, now.month, now.day + 1);
      store.schedule.blocks.add(Block(id: 'b', days: [now.weekday], start: 22 * 60, end: 23 * 60, label: 'Musculation'));
      await montrer(tester, [revient('Montage', 20 * 60)]);
      final bloc = find.ancestor(of: find.text('Musculation'), matching: find.byType(LigneAgenda));
      await tester.tap(find.descendant(of: bloc, matching: find.byTooltip('Mettre un autre jour')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(ymd(demain))));
      await tester.pumpAndSettle();
      // La même heure, puisqu'elle est libre ; rien à retenir de plus pour un bloc.
      expect(find.byType(SwitchListTile), findsNothing);
      await tester.tap(find.text('Mettre à 22 h'));
      await tester.pumpAndSettle();
      bool y(DateTime d) => store.journee(d).any((x) => x.nom == 'Musculation');
      expect((y(now), y(demain), y(DateTime(now.year, now.month, now.day + 7))), (false, true, true));
      expect(store.schedule.blocks.single.days, [now.weekday]);
      expect(find.text('${shortDay(demain)}, 22 h : Musculation'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect((y(now), y(demain)), (true, false));
    }, width: width);
  }

  ecran('huit heures : le compte est bon ; en dessous, l\'alerte dit ce qui manque', (tester) async {
    await montrer(tester, [revient('Montage', 8 * 60, duree: 300), revient('Trame', 14 * 60, duree: 180)]);
    expect(find.text('8 h de travail'), findsWidgets);
    expect(find.text('Fin à 17 h'), findsWidgets);
    expect(find.byIcon(Icons.warning_rounded), findsNothing);
    store.reglerDuree(store.tasks.first, 210, true);
    await tester.pumpAndSettle();
    expect(find.text('6 h 30 de travail'), findsWidgets);
    expect(find.text('Il manque 1 h 30 · fin à 17 h'), findsWidgets);
    expect(find.byIcon(Icons.warning_rounded), findsWidgets);
    // Un appui dit ce qui compte.
    await tester.tap(find.text('6 h 30 de travail').first);
    await tester.pumpAndSettle();
    expect(find.text('6 h 30 / 8 h'), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
  });

  ecran('« Décaler » pousse la journée, montre sa fin, et s\'annule', (tester) async {
    final a = revient('Montage', 8 * 60, duree: 300), b = revient('Trame', 13 * 60, duree: 180);
    await montrer(tester, [a, b]);
    await tester.tap(find.text('Décaler'));
    await tester.pumpAndSettle();
    expect(find.byType(DecalerSheet), findsOneWidget);
    await tester.tap(find.text('11 h'));
    await tester.pumpAndSettle();
    expect(find.text('Je commence à 11 h'), findsOneWidget);
    expect(find.descendant(of: find.byType(DecalerSheet), matching: find.text('Fin à 19 h')), findsOneWidget);
    expect(a.heures, isEmpty); // rien n'a bougé tant qu'il n'a pas validé
    await tester.tap(find.text('Décaler la journée'));
    await tester.pumpAndSettle();
    expect((a.heures[today], b.heures[today]), (660, 960));
    expect(find.text('Début à 11 h · fin à 19 h'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect((a.heures.length, b.heures.length), (0, 0));
  });

  for (final width in [340.0, 411.0, 640.0]) {
    ecran('rien ne déborde à $width px', (tester) async {
      await montrer(tester, [
        revient('🎤 Micro-trottoir du quartier · Vlog', 11 * 60 + 30, duree: 90),
        revient('Une tâche au nom vraiment très long pour un si petit écran', null),
      ], [
        {'start': 22 * 60 + 30, 'label': '📖 Lecture et détente après une journée bien remplie · coucher à 22 h'},
      ]);
      expect(tester.takeException(), isNull);
      expect(find.byType(Avenir), findsOneWidget);
    }, width: width);
  }
}
