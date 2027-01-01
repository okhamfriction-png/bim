// « Prévoir » : une tâche ouverte montre ses gestes en icônes, et se pose un jour du mois en cours ou du
// mois d'après. Mêmes règles au bureau (bureau/calendrier.test.mjs).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bim/avenir.dart';
import 'package:bim/file_idees.dart';
import 'package:bim/heures.dart';
import 'package:bim/models.dart';
import 'package:bim/prevoir.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
import 'package:bim/tout.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now(), today = ymd(now);
  DateTime plus(int n) => DateTime(now.year, now.month, now.day + n);

  // Les vraies lettres : la police d'essai est trop large pour juger de ce qui tient sur une ligne.
  setUpAll(() async {
    final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(File('$dir/Roboto-$w.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
    store.schedule.events.clear();
  });

  Task add(String title, {String note = '', String? pickedOn, bool call = false, Map<String, dynamic>? meta}) {
    final t = Task(id: title, title: title, note: note, domain: 'Personnel', meta: meta ?? {})
      ..pickedOn = pickedOn
      ..call = call;
    store.tasks.add(t);
    return t;
  }

  test('le calendrier va d\'aujourd\'hui à la fin du mois d\'après, sans les semaines passées', () {
    final l = moisAvenir(DateTime(2026, 12, 29));
    expect([for (final m in l) (m.premier.month, m.semaines.length)], [(12, 1), (1, 5)]);
    expect([for (final d in l.first.semaines.single) d?.day], [28, 29, 30, 31, null, null, null]);
    expect([for (final d in l.last.semaines.first) d?.day], [null, null, null, null, 1, 2, 3]);
    expect(l.last.semaines.last.first!.day, 25);
    // Tous les jours y sont une fois, et une seule.
    for (var i = 0; i < 400; i++) {
      final n = DateTime(2026, 1, 1 + i);
      final jours = [
        for (final m in moisAvenir(n))
          for (final s in m.semaines)
            for (final d in s)
              if (d != null && !d.isBefore(n)) ymd(d)
      ];
      expect(jours.toSet().length, jours.length);
      expect(jours.first, ymd(n));
      expect(jours.last, ymd(finAvenir(n)));
      expect(jours.length, joursAvenir(n) + 1, reason: ymd(n));
    }
  });

  test('une ligne qui ne fait que redire le titre ne s\'affiche pas', () {
    final t = add('Étendre le linge', note: 'Vide le lave-linge.\nMaison · Étendre le linge');
    expect(t.consignes, 'Vide le lave-linge.');
    expect(t.note, contains('Maison'));
  });

  Future<void> show(WidgetTester tester, Task t, [double width = 411]) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
                listenable: store,
                builder: (_, _) => SingleChildScrollView(child: TaskLine(t, showPrio: true, onDone: () {}))))));
    await tester.tap(find.text(t.title).first);
    await tester.pumpAndSettle();
  }

  for (final width in [340.0, 381.0, 480.0]) {
    testWidgets('ouverte : trois icônes, aucun bouton écrit, à $width px', (tester) async {
      await show(tester, add('Étendre le linge', note: 'Vide le lave-linge.'), width);
      expect(tester.takeException(), isNull);
      for (final tip in ['Mettre dans Today', 'Prévoir un jour', 'Modifier la tâche']) {
        expect(find.byTooltip(tip), findsOneWidget);
        expect(find.text(tip), findsNothing);
      }
      // Dès 380 px, tout tient sur la ligne des priorités.
      if (width >= 380) {
        expect((tester.getCenter(find.text('P0')).dy - tester.getCenter(find.byTooltip('Prévoir un jour')).dy).abs(),
            lessThan(4));
      }
    });
  }

  testWidgets('Today s\'allume, puis s\'éteint', (tester) async {
    final t = add('Étendre le linge');
    await show(tester, t);
    await tester.tap(find.byTooltip('Mettre dans Today'));
    await tester.pumpAndSettle();
    // Dans la journée, elle prend une heure ; refermée sans choisir, elle reste où elle est.
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(t.pickedOn, isNull);
    await tester.tap(find.byTooltip('Mettre dans Today'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mettre à'));
    await tester.pumpAndSettle();
    expect(t.pickedOn, today);
    expect(t.heureLe(DateTime.now()), isNotNull);
    await tester.tap(find.byTooltip('Remettre dans To do'));
    await tester.pumpAndSettle();
    expect(t.pickedOn, isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('un jour choisi : posée, lisible sur sa ligne, annulable, retirable', (tester) async {
    final t = add('Étendre le linge', pickedOn: today);
    final jour = finAvenir(now); // le dernier jour du mois d'après
    await show(tester, t);
    await tester.tap(find.byTooltip('Prévoir un jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(ymd(jour))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 h'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 10 h'));
    await tester.pumpAndSettle();
    expect((t.pickedOn, t.heureLe(jour)), (ymd(jour), 600));
    expect(Store.stays(t), isTrue);
    expect(store.prevuLe(jour), [t]);
    expect(find.text(shortDay(jour)), findsOneWidget);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(t.pickedOn, today);

    store.poserLe(t, jour);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Prévoir un jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retirer de ce jour'));
    await tester.pumpAndSettle();
    expect(t.pickedOn, isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('un jour passé ne se choisit pas', (tester) async {
    final t = add('Étendre le linge');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: JourSheet(aPlacer(t, DateTime(2026, 12, 31)), now: DateTime(2026, 12, 31))))));
    await tester.tap(find.byKey(const ValueKey('2026-12-30')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(JourSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('une tâche qui revient : le jour, puis son thème', (tester) async {
    final t = add('Micro-trottoir', meta: {
      'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'depuis': ymd(plus(-3)),
    });
    await show(tester, t);
    expect(find.byTooltip('Mettre dans Today'), findsNothing);
    await tester.tap(find.byTooltip('Prévoir un jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(ymd(finAvenir(now)))));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeSheet), findsOneWidget);
    // Le calendrier déplace. Pour garder aussi celle d'aujourd'hui, il le dit.
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await tester.tap(find.byType(SwitchListTile));
    await tester.enterText(find.byType(TextField), 'Le courage');
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 h'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 10 h'));
    await tester.pumpAndSettle();
    final jour = finAvenir(now);
    expect((t.themeDit(jour), t.heureLe(jour), t.heure), ('Le courage', 600, null));
    expect((t.skipped.isEmpty, t.dueOn(now)), (true, true));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('déplacée par le calendrier, elle quitte Today, même déjà prévue ce jour-là', (tester) async {
    final jour = plus(1);
    final t = add('Défi social', meta: {
      'repete': 'jours', 'jours': [now.weekday], 'depuis': ymd(plus(-3)),
      'heures': {ymd(jour): 1080}, 'themes': {ymd(jour): ['Compliments']},
    });
    final avant = '${t.meta}';
    await show(tester, t);
    expect(store.journee().where((x) => x.tache == t), hasLength(1));
    await tester.tap(find.byTooltip('Prévoir un jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(ymd(jour))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 18 h'));
    await tester.pumpAndSettle();
    expect(store.journee().where((x) => x.tache == t), isEmpty);
    expect((t.themeDit(jour), t.heureLe(jour), store.prevuLe(jour).contains(t)), ('Compliments', 1080, true));
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect('${t.meta}', avant);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('d\'aujourd\'hui à demain : l\'heure et le thème dans la même fiche, puis annuler', (tester) async {
    final demain = plus(1);
    final t = add('Révisions IT', meta: {
      'repete': 'jours', 'jours': [now.weekday], 'depuis': ymd(plus(-3)),
      'heures': {today: 660}, 'themes': {today: ['Angular', 'Les services']},
    });
    final avant = '${t.meta}';
    await show(tester, t);
    await tester.tap(find.byTooltip('Passer à demain'));
    await tester.pumpAndSettle();
    // La même heure, si elle est libre ; ses thèmes la suivent.
    expect(find.text('Mettre à 11 h'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await tester.tap(find.text('Les services'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 11 h'));
    await tester.pumpAndSettle();
    expect((t.themeDit(demain), t.heureLe(demain), t.themeDit(now)), ('Angular', 660, ''));
    expect((store.prevuLe(demain).contains(t), t.dueOn(now)), (true, false));
    expect(find.text('${shortDay(demain)}, 11 h : Révisions IT'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect('${t.meta}', avant);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('une tâche simple de Today passe à demain avec son heure', (tester) async {
    final t = add('Étendre le linge', pickedOn: today, meta: {'heures': {today: 960}});
    await show(tester, t);
    await tester.tap(find.byTooltip('Passer à demain'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 16 h'));
    await tester.pumpAndSettle();
    expect([t.pickedOn, t.heures], [ymd(plus(1)), {ymd(plus(1)): 960}]);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect([t.pickedOn, t.heures], [today, {today: 960}]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('un appel est dans Today d\'office : rien à déplacer', (tester) async {
    await show(tester, add('Appeler Paul', call: true));
    expect(find.byTooltip('Prévoir un jour'), findsNothing);
    expect(find.byTooltip('Mettre dans Today'), findsNothing);
    expect(find.byTooltip('Modifier la tâche'), findsOneWidget);
  });
}
