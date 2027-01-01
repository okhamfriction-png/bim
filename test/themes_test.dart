import 'package:bim/avenir.dart';
import 'package:bim/file_idees.dart';
import 'package:bim/heures.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
import 'package:bim/tout.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  setUp(() => store.tasks.clear());

  final n = DateTime.now();
  DateTime dans(int j) => DateTime(n.year, n.month, n.day + j);
  Task tache(String titre, Map<String, dynamic> meta, {List<int>? jours}) => Task(title: titre, meta: {
        'repete': 'jours',
        'jours': jours ?? [1, 2, 3, 4, 5, 6, 7],
        'depuis': '2026-12-01',
        ...meta,
      });
  Task micro() {
    final t = tache('Micro-trottoir', {'formatIdees': 'micro', 'type': 'micro', 'compte': 'conversations'});
    for (final x in ['Le regard', 'La peur', 'Le silence']) {
      t.ajouterIdee(x);
    }
    return t;
  }

  test('un thème écrit pour un jour entre dans les idées, et n’est lu que ce jour-là', () {
    final t = micro();
    t.prevoir(dans(8), ['  l’argent   au travail ']);
    expect(t.themesOn(dans(8)), ['L’argent au travail']);
    expect(t.themesOn(dans(7)), isEmpty);
    expect(t.idees.last, {'texte': 'L’argent au travail', 'etat': 'reserve'});
    // La même, écrite autrement : celle de la liste, pas un doublon.
    t.prevoir(dans(8), ['l’ARGENT au travail']);
    expect(t.idees.length, 4);
    expect(t.themesOn(dans(8)), ['L’argent au travail']);
  });

  test('une idée ne se fait qu’une fois : reprévue, elle change de jour', () {
    final t = micro();
    t.prevoir(dans(2), ['La peur']);
    expect(t.themePrevu('La peur', sauf: dans(4)), dans(2));
    t.prevoir(dans(4), ['La peur']);
    expect(t.themesOn(dans(2)), isEmpty);
    expect(t.themesOn(dans(4)), ['La peur']);
    t.prevoir(dans(4), []);
    expect(t.meta.containsKey('themes'), isFalse);
  });

  test('faite un autre jour, elle n’est plus prévue ; décochée, elle le redevient', () {
    final t = micro();
    t.prevoir(dans(3), ['La peur']);
    t.archiverIdee('La peur', ymd(n));
    expect(t.themesOn(dans(3)), isEmpty);
    t.restaurerIdee('La peur');
    expect(t.themesOn(dans(3)), ['La peur']);
    // Devenue une vidéo de Publier : « faite » pour les idées, mais toujours prévue.
    t.meta['idees'] = [
      for (final i in t.idees) i['texte'] == 'La peur' ? {...i, 'etat': 'faite', 'video': 'S-0009'} : i
    ];
    expect(t.themesOn(dans(3)), ['La peur']);
  });

  test('un thème fait venir la tâche hors de ses jours, même une semaine avec les enfants', () {
    final d = dans(5);
    final autres = [for (var i = 1; i <= 7; i++) if (i != d.weekday) i];
    final t = tache('Défi impro', {'formatIdees': 'jeu', 'jamaisAvec': true}, jours: autres);
    expect([t.dueOn(d), t.dueOn(d, kids: true)], [false, false]);
    t.prevoir(d, ['Le stagiaire']);
    expect([t.dueOn(d), t.dueOn(d, kids: true)], [true, true]);
    t.prevoir(d, []);
    expect(t.dueOn(d), isFalse);
    // Une tâche qui ne revient pas n'a pas de jours à elle.
    expect((Task(title: 'Simple')..prevoir(d, ['X'])).dueOn(d), isFalse);
  });

  test('YouTube : le sujet du mardi vaut jusqu’au samedi, et l’idée se finit ce jour-là', () {
    final t = tache('YouTube long', {
      'formatIdees': 'youtube',
      'finIdeeJour': 6,
      'titresJour': {'2': 'YouTube · écrire', '4': 'YouTube · filmer', '6': 'YouTube · monter'},
    }, jours: [2, 4, 6]);
    final mardi = DateTime(2027, 1, 5), jeudi = DateTime(2027, 1, 7), samedi = DateTime(2027, 1, 9);
    t.prevoir(mardi, ['Rater et recommencer']);
    expect(t.themesOn(jeudi), ['Rater et recommencer']);
    expect(t.themeDit(samedi), 'Rater et recommencer');
    expect(t.themesOn(DateTime(2027, 1, 12)), isEmpty);
    expect(t.dueOn(DateTime(2027, 1, 6)), isFalse); // le mercredi reste un jour sans
    expect([t.sujetSuivi(mardi), t.sujetSuivi(jeudi), t.sujetSuivi(samedi)], [true, true, false]);
    t.prevoir(jeudi, ['Autre sujet']);
    expect(t.themesOn(samedi), ['Autre sujet']);
  });

  test('sans idées : le thème reste un texte, et celui d’un jour manqué se repropose', () {
    final t = tache('Entretien Java', {'type': 'admin'});
    t.meta['themes'] = {ymd(dans(-2)): ['Kafka'], ymd(dans(-1)): ['Spring'], ymd(dans(-80)): ['Vieux']};
    t.meta['faits'] = [ymd(dans(-1))];
    expect(t.themesProposes(dans(1)).map((i) => i['texte']), ['Kafka']);
    t.prevoir(dans(1), ['Kafka']);
    expect(t.idees, isEmpty);
    expect((t.meta['themes'] as Map).containsKey(ymd(dans(-80))), isFalse);
    expect(t.themesProposes(dans(2)), isEmpty); // déjà prévu demain
  });

  test('une idée écrite sur plusieurs lignes n’est pas recopiée quand on la choisit', () {
    final t = micro();
    t.meta['idees'] = [{'texte': 'Un titre\n\nLa suite', 'etat': 'reserve'}];
    expect(t.ajouterIdee('Un titre\n\nLa suite'), isFalse);
    t.prevoir(dans(1), ['Un titre\n\nLa suite']);
    expect(t.idees.length, 1);
    expect(t.themeDit(dans(1)), 'Un titre');
  });

  test('un jour à venir : ce qui revient, ce qui y est posé, ce qui échoit', () {
    final d = dans(3);
    final a = micro(), b = Task(title: 'Posée'), c = Task(title: 'Échéance', meta: {'avant': ymd(d)});
    final e = Task(title: 'To do'), v = Task(title: 'Autre jour', meta: {'avant': ymd(dans(9))});
    for (final t in [a, b, c, e, v]) {
      store.add(t);
    }
    expect(store.prepare(d), isFalse);
    store.poserLe(b, d);
    expect(store.prevuLe(d).map((t) => t.title).toSet(), {'Micro-trottoir', 'Posée', 'Échéance'});
    expect(store.prepare(d), isTrue);
    expect(Store.stays(b), isTrue); // d'ici là, elle attend dans To do
    store.poserLe(b, null);
    expect(store.prepare(d), isFalse);
  });

  test('retirer un seul jour à venir : elle revient au suivant, et son thème n’est pas perdu', () {
    final d = dans(3);
    final t = micro();
    store.add(t);
    t.prevoir(d, ['La peur']);
    final undo = store.retirerDu(t, d);
    expect((store.prevuLe(d).length, store.prevuLe(dans(4)).length, store.prepare(d)), (0, 1, false));
    expect(t.themePrevu('La peur'), isNull); // libre pour un autre jour
    undo();
    expect((store.prevuLe(d).single, t.themeDit(d), t.meta.containsKey('sauf')), (t, 'La peur', false));
    // Remise après coup : comme avant. Un thème repris ailleurs entre-temps ne revient pas.
    store.retirerDu(t, d);
    t.prevoir(dans(5), ['La peur']);
    store.remettreLe(t, d);
    expect((store.prevuLe(d).single, t.themeDit(d), t.themeDit(dans(5))), (t, '', 'La peur'));
  });

  test('retirer une tâche posée, ou à échéance ce jour-là : elle retourne dans To do', () {
    final d = dans(3), jour = ymd(d);
    final t = Task(title: 'Virement', meta: {'avant': jour}), autre = Task(title: 'Autre', meta: {'avant': ymd(dans(9))});
    store.add(t);
    store.add(autre);
    store.poserLe(t, d);
    store.poserLe(autre, d);
    final undo = store.retirerDu(t, d);
    store.retirerDu(autre, d);
    expect((store.prevuLe(d).length, t.deadline, autre.deadline), (0, '', ymd(dans(9))));
    undo();
    expect((store.prevuLe(d).single, t.pickedOn, t.deadline), (t, jour, jour));
  });

  Future<void> monter(WidgetTester tester, Widget w) async {
    tester.view.physicalSize = const Size(1170, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w))));
    await tester.pumpAndSettle();
  }

  Finder croix(String nom) => find.descendant(
      of: find.ancestor(of: find.text(nom), matching: find.byType(InkWell)).first,
      matching: find.byTooltip('Retirer de ce jour'));

  testWidgets('À venir : les jours glissent aussi à la souris', (tester) async {
    await monter(tester, const Avenir());
    final jours = find.descendant(of: find.byType(Avenir), matching: find.byType(ListView));
    double place() => tester.state<ScrollableState>(find.descendant(of: jours, matching: find.byType(Scrollable))).position.pixels;
    expect(place(), 0);
    await tester.drag(jours, const Offset(-250, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(place(), greaterThan(150));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('À venir : une idée et une heure pour demain, puis on retire l’idée', (tester) async {
    final t = micro();
    store.add(t);
    await monter(tester, const Avenir());
    await tester.tap(find.text('Micro-trottoir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('La peur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 h'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 10 h'));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeSheet), findsNothing);
    expect((t.themesOn(dans(1)).single, t.heureLe(dans(1))), ('La peur', 600));
    expect(find.text('La peur'), findsOneWidget); // sous le nom de la tâche
    await tester.tap(find.text('Micro-trottoir'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(ThemeSheet), matching: find.text('La peur')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à 10 h'));
    await tester.pumpAndSettle();
    expect((t.themesOn(dans(1)).length, t.heureLe(dans(1))), (0, 600));
    await tester.pump(const Duration(seconds: 3)); // la synchro, après deux secondes
  });

  testWidgets('face cam : plusieurs thèmes pour un même jour', (tester) async {
    final t = tache('Face cam courte', {'formatIdees': 'face', 'compte': 'vidéos'});
    t.ajouterIdee('A');
    t.ajouterIdee('B');
    store.add(t);
    await monter(tester, const Avenir());
    await tester.tap(find.text('Face cam courte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.enterText(find.byType(TextField), 'nouvelle');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mettre à'));
    await tester.pumpAndSettle();
    expect(t.themesOn(dans(1)), ['A', 'Nouvelle']);
    expect(find.text('A · Nouvelle'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // la synchro, après deux secondes
  });

  testWidgets('le + d’un jour : une tâche du To do, et une tâche hors de ses jours', (tester) async {
    final d = dans(1);
    final t = tache('Défi impro', {'formatIdees': 'jeu'},
        jours: [for (var i = 1; i <= 7; i++) if (i != d.weekday) i]);
    final s = Task(title: 'Appeler la salle');
    store.add(t);
    store.add(s);
    await monter(tester, const Avenir());
    expect(find.text('Défi impro'), findsNothing);
    await tester.tap(find.byTooltip('Ajouter à ce jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appeler la salle'));
    await tester.pumpAndSettle();
    // Ce jour-là, à une heure.
    await tester.tap(find.textContaining('Mettre à'));
    await tester.pumpAndSettle();
    expect((s.pickedOn, s.heureLe(d)), (ymd(d), 540));
    await tester.tap(find.byTooltip('Ajouter à ce jour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Défi impro'));
    await tester.pumpAndSettle();
    // Sans thème aussi, elle vient ce jour-là.
    await tester.tap(find.textContaining('Mettre à'));
    await tester.pumpAndSettle();
    expect(find.text('Défi impro'), findsOneWidget);
    expect((t.ajoutee.single, t.heureLe(d), store.prepare(d)), (ymd(d), 600, true));
    await tester.tap(croix('Appeler la salle'));
    await tester.pumpAndSettle();
    expect(s.pickedOn, isNull);
    await tester.pump(const Duration(seconds: 3)); // la synchro, après deux secondes
  });

  testWidgets('la croix : tout se retire d’un jour, s’annule, et se remet par le +', (tester) async {
    final d = dans(1);
    final t = micro(), e = Task(title: 'Échéance', meta: {'avant': ymd(d)});
    t.prevoir(d, ['La peur']);
    store.add(t);
    store.add(e);
    await monter(tester, const Avenir());
    await tester.tap(croix('Micro-trottoir'));
    await tester.pumpAndSettle();
    expect(find.text('Micro-trottoir'), findsNothing);
    expect(find.text('Pas demain : Micro-trottoir'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('La peur'), findsOneWidget);
    await tester.tap(croix('Micro-trottoir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajouter à ce jour'));
    await tester.pumpAndSettle();
    expect(find.text('Retirées de ce jour'), findsOneWidget);
    await tester.tap(find.text('Micro-trottoir'));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeSheet), findsNothing); // sans rien redemander
    expect(find.text('La peur'), findsOneWidget);
    await tester.tap(croix('Échéance'));
    await tester.pumpAndSettle();
    expect(find.text('Sans date limite : Échéance'), findsOneWidget);
    expect(e.deadline, '');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('le jour venu : le thème se lit sur la ligne, et passe devant en cochant', (tester) async {
    final t = micro();
    t.meta.remove('compte');
    t.prevoir(n, ['Le silence']);
    store.add(t);
    await monter(tester, TaskLine(t, onDone: () {}));
    expect(find.text('Le silence'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('J’ai réalisé cette idée')); // déjà ouverte
    await tester.pumpAndSettle();
    expect(store.isDone(t), isTrue);
    expect(t.idees.last['etat'], 'faite');
    await tester.pump(const Duration(seconds: 3)); // la synchro, après deux secondes
  });

  testWidgets('face cam : ce qui était prévu aujourd’hui est déjà coché', (tester) async {
    final t = tache('Face cam courte', {'formatIdees': 'face', 'compte': 'vidéos'});
    for (final x in ['A', 'B', 'C']) {
      t.ajouterIdee(x);
    }
    t.prevoir(n, ['C', 'B']);
    store.add(t);
    await monter(tester, TaskLine(t, onDone: () {}));
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 2 pts'));
    await tester.pumpAndSettle();
    expect(t.countOn(n), 2);
    expect(t.suggestions.map((i) => i['texte']), ['A']);
    await tester.pump(const Duration(seconds: 3)); // la synchro, après deux secondes
  });
}
