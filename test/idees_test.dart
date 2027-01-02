import 'package:bim/idees.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/themes.dart';
import 'package:bim/tout.dart';
import 'package:bim/trame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  Task example() {
    final t = Task(
      title: 'Story',
      note: 'Consigne\n💡 A',
      meta: {
        'repete': 'jours',
        'jours': [1, 2, 3, 4, 5, 6, 7],
        'formatIdees': 'story',
      },
    );
    for (final text in ['A', 'B', 'C', 'D']) {
      t.ajouterIdee(text);
    }
    t.meta['idees'][0]['etat'] = 'prevue';
    return t;
  }

  testWidgets('P0 avant P4, archives et corbeille restaurable sur téléphone', (tester) async {
    tester.view.physicalSize=const Size(375,780);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    store.tasks.clear();
    final t=example();
    t.remettreIdee({...t.ideeDe('A'),'priorite':4});
    t.remettreIdee({...t.ideeDe('B'),'priorite':0});
    t.archiverIdee('C');
    t.archiverIdee('D','2026-12-30');
    store.add(t);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:CarnetIdees())));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('B')).dy,lessThan(tester.getTopLeft(find.text('A')).dy));
    await tester.tap(find.text('P0 · 1'));
    await tester.pumpAndSettle();
    expect(find.text('A'),findsNothing);
    await tester.tap(find.text('Corbeille 1'));
    await tester.pumpAndSettle();
    expect(find.text('D'),findsOneWidget);
    expect(find.text('C'),findsNothing);
    await tester.tap(find.byTooltip('Remettre dans les idées'));
    await tester.pumpAndSettle();
    expect(t.suggestions.any((i)=>i['texte']=='D'),isTrue);
    t.jeterIdee('A');
    expect(enCorbeille(t.ideeDe('A')),isTrue);
    t.restaurerIdee('A');
    expect(t.ideeDe('A')['priorite'],4);
    expect(tester.takeException(),isNull);
    await tester.pump(const Duration(seconds:5));
  });

  test('annulation restaure seulement le choix du jour', () {
    final t = example();
    expect(t.ajouterIdee(' A '), isFalse);
    expect(t.consignes, 'Consigne');
    expect(t.archiverIdee('D', ymd(DateTime.now())), isTrue);
    store.setCount(t, 2);
    store.setCount(t, 5);
    expect(t.suggestions.length, 3);
    store.setCount(t, 0);
    expect(t.suggestions.length, 4);
    expect(t.idees.first['etat'], 'prevue');
  });
  testWidgets('catalogue en lecture puis choix de la quatrième idée', (
    tester,
  ) async {
    final t = example();
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: CarnetIdees())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('D'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TaskLine(t, onDone: () {})),
      ),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('D'));
    await tester.pumpAndSettle();
    expect(t.suggestions.length, 4);
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.idees.last['etat'], 'faite');
    expect(store.isDone(t), isTrue);
    expect(t.suggestions.length, 3);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam, deux cases donnent deux points et annulation', (
    tester,
  ) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TaskLine(t, onDone: () {})),
      ),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    for (final i in [0, 1]) {
      await tester.tap(find.byType(CheckboxListTile).at(i));
      await tester.pumpAndSettle();
    }
    final save = find.text('Enregistrer · 2 pts');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 2);
    expect(store.unitPoints(t), 1);
    expect(t.suggestions.length, 2);
    store.setCount(t, 0);
    expect(t.suggestions.length, 4);
    await tester.pump(const Duration(seconds: 5));
  });

  Future<void> cocher(WidgetTester tester, Task t) async {
    store.tasks.clear();
    store.add(t);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: TaskLine(t, onDone: () {}))),
    );
    await tester.tap(find.byIcon(Icons.radio_button_unchecked_rounded).first);
    await tester.pumpAndSettle();
  }

  testWidgets('face cam, une idée nouvelle : écrite, validée, un point', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    await cocher(tester, t);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'le regard  des autres');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    expect(t.idees.last['texte'], 'Le regard des autres');
    expect(t.idees.last['etat'], 'faite');
    expect(t.suggestions.length, 4);
    // Décochée : l'idée n'est pas perdue, elle rejoint la liste.
    store.setCount(t, 0);
    expect(t.suggestions.length, 5);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam, deux idées nouvelles et une piochée, puis une déjà faite', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    t.archiverIdee('D', '2026-01-01');
    await cocher(tester, t);
    await tester.enterText(find.byType(TextField), 'une première');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value, isTrue);
    // Annuler ne laisserait rien : elle n'est pas encore dans la tâche.
    expect(t.idees.length, 4);
    await tester.tap(find.text('A'));
    await tester.enterText(find.byType(TextField), 'd');
    await tester.pumpAndSettle();
    expect(find.text('Cette idée est déjà faite'), findsOneWidget);
    expect(find.text('Enregistrer · 2 pts'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'une seconde');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 3 pts'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 3);
    expect(t.suggestions.map((i) => i['texte']), ['B', 'C']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam sans plus aucune idée : on peut encore en écrire une', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    t.meta['idees'] = [];
    await cocher(tester, t);
    await tester.enterText(find.byType(TextField), 'seule');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('story : trois piochées et deux écrites à la suite, cinq points', (tester) async {
    final t = example();
    await cocher(tester, t);
    expect(store.valueToday, 0);
    expect(find.text('Terminer sans idée'), findsOneWidget);
    for (final x in ['les coulisses', 'le regard']) {
      await tester.enterText(find.byType(TextField), x);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    for (final x in ['A', 'B', 'D']) {
      await tester.tap(find.text(x));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Enregistrer · 5 pts'));
    await tester.pumpAndSettle();
    expect(store.isDone(t), isTrue);
    expect(store.valueToday, 5);
    expect(store.history(from: DateTime.now()).single.points, 5);
    expect(t.suggestions.map((i) => i['texte']), ['C']);
    // « Annuler » : les points s'en vont, les idées reviennent, les deux nouvelles comprises.
    store.toggleDone(t);
    expect(store.valueToday, 0);
    expect(t.suggestions.length, 6);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('story qui compte : sans idée, on dit combien', (tester) async {
    final t = example()..meta['compte'] = 'stories';
    await cocher(tester, t);
    await tester.tap(find.text('Terminer sans idée'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Combien de stories'), findsOneWidget);
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 10);
    expect([t.countSay(1), t.countSay(10)], ['1 story', '10 stories']);
    expect(t.suggestions.length, 4);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('micro-trottoir : deux idées, puis le nombre de conversations', (tester) async {
    final t = example()
      ..meta['formatIdees'] = 'micro'
      ..meta['compte'] = 'conversations';
    await cocher(tester, t);
    await tester.tap(find.text('A'));
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer · 2 idées'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsWidgets); // proposé d'office
    await tester.tap(find.byIcon(Icons.add_circle_outline_rounded));
    await tester.pumpAndSettle();
    expect(t.suggestions.length, 4); // rien n'est fait tant que ce n'est pas enregistré
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 3);
    expect(t.suggestions.map((i) => i['texte']), ['B', 'D']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('une tâche d’une seule fois : ses idées comptent, et plus après l’avoir rouverte', (tester) async {
    final t = Task(title: 'Écrire des scripts', meta: {'formatIdees': 'montage'});
    for (final x in ['A', 'B', 'C']) {
      t.ajouterIdee(x);
    }
    await cocher(tester, t);
    expect(store.valueToday, 0);
    await tester.tap(find.text('A'));
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer · 2 pts'));
    await tester.pumpAndSettle();
    expect(t.status, 'done');
    expect(store.valueToday, 2);
    store.toggleDone(t);
    expect(store.valueToday, 0);
    expect(t.suggestions.length, 3);
    store.toggleDone(t);
    expect(store.valueToday, 1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('une idée tient sur une ligne, et se lit en entier au bout', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    final t = example();
    const longue = 'Quel défi pour la semaine prochaine ? Pose la question en boîte, puis réponds en privé à chacun.';
    t.ajouterIdee(longue);
    await cocher(tester, t);
    final haut = {for (final e in tester.renderObjectList<RenderBox>(find.byType(CheckboxListTile))) e.size.height};
    expect(haut.length, 1);
    expect(haut.single, lessThan(50));
    expect(find.byTooltip('Lire en entier'), findsOneWidget);
    await tester.tap(find.byTooltip('Lire en entier'));
    await tester.pumpAndSettle();
    expect(find.textContaining('réponds en privé'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  test('un sujet trop long se coupe entre deux mots, la suite reprend au mot entier', () {
    final i = {'texte': 'Aborder sans être lourd : les signaux à lire avant de parler · Accroche'};
    expect(sujet(i), 'Aborder sans être lourd : les signaux à lire avant de…');
    expect(ligneIdee(i), 'parler · Accroche');
  });

  testWidgets('clavier ouvert : le champ et le bouton restent à l’écran', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 892);
    addTearDown(tester.view.reset);
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    for (var i = 0; i < 15; i++) {
      t.ajouterIdee('Idée numéro $i, assez longue pour tenir sur deux lignes dans la liste');
    }
    await cocher(tester, t);
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.enterText(find.byType(TextField), 'une idée');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(find.byType(FilledButton)).dy, lessThanOrEqualTo(892 - 330));
    expect(tester.getTopLeft(find.byType(TextField)).dy, greaterThan(0));
    await tester.tap(find.text('Enregistrer · 1 pt'));
    await tester.pumpAndSettle();
    expect(t.countOn(DateTime.now()), 1);
    await tester.pump(const Duration(seconds: 5));
  });

  // Une semaine de contenu : une tâche par catégorie, sauf le vlog et la face cam.
  Task sortie(String title, String? format, {double rank = 0}) => Task(
    title: title,
    domain: 'Contenu',
    meta: {
      'type': 'video',
      'repete': 'jours',
      'jours': [1, 2, 3, 4, 5, 6, 7],
      'formatIdees': ?format,
    },
  )..rank = rank;
  (Task, Task, Task) semaine() {
    final yt = sortie('✍️ Trame YouTube', null), defi = sortie('🎯 Défi social · Vlog', 'jeu');
    final story = sortie('📲 Story + prospects', 'story');
    yt.ajouterIdee('Une trame');
    store.tasks.clear();
    for (final t in [yt, defi, story]) {
      store.add(t);
    }
    return (yt, defi, story);
  }

  test('une idée se range dans la tâche de sa catégorie, sinon chez YouTube', () {
    final (yt, defi, story) = semaine();
    expect([for (final t in [yt, defi, story]) genreDe(t)], ['youtube', 'defi', 'story']);
    expect(noterIdee('  un café  offert ', 'defi', yt), defi);
    expect(defi.idees.single, {'texte': 'Un café offert', 'etat': 'reserve', 'genre': 'defi'});
    expect(noterIdee('une journée à Paris', 'vlog', yt), yt);
    expect(noterIdee('le regard des autres', 'face', story), yt);
    expect([for (final i in yt.idees) iconeIdee(i, yt)], [null, 'vlog', 'face']);
    // Vide, ou déjà là aux majuscules près : rien ne s'ajoute.
    expect(noterIdee(' ', 'defi', yt), isNull);
    expect(noterIdee('UN CAFÉ OFFERT', 'defi', yt), isNull);
    expect(defi.idees.length, 1);
    // Un montage se note dans les montages, quelle que soit la vidéo.
    final montage = sortie('✂️ Montage', 'montage');
    store.add(montage);
    expect(noterIdee('monter la story', 'story', montage), montage);
  });

  test('changer la catégorie déplace l’idée, sauf si un jour compte sur elle', () {
    final (yt, defi, story) = semaine();
    expect(changerGenre('Une trame', 'defi', yt), defi);
    expect(yt.idees, isEmpty);
    expect(defi.idees.single['genre'], 'defi');
    final demain = DateTime.now().add(const Duration(days: 1));
    defi.prevoir(demain, ['Une trame']);
    expect(changerGenre('Une trame', 'story', defi), defi);
    expect(defi.idees.single['genre'], 'story');
    expect(story.idees, isEmpty);
    expect(defi.themesOn(demain), ['Une trame']);
  });

  testWidgets('ajouter une idée demande sa catégorie et la montre où elle est rangée', (tester) async {
    tester.view.physicalSize = const Size(411 * 3, 914 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (yt, defi, story) = semaine();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CarnetIdees()))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajouter une idée'));
    // Le clavier prend la moitié de l'écran : tout doit rester visible au-dessus.
    tester.view.viewInsets = const FakeViewPadding(bottom: 596 * 3);
    await tester.pumpAndSettle();
    expect(find.text('Idée de vidéo'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Ajouter')).dy, lessThan(914 - 596));
    Finder sorte(String nom) => find.descendant(of: find.byType(GenresIdee), matching: find.text(nom));
    for (final (nom, _) in genresIdee.values) {
      expect(sorte(nom), findsOneWidget);
    }
    // Rien d'écrit, rien de choisi : la fiche dit quoi faire.
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Écris ton idée'), findsOneWidget);
    expect(find.text('Choisis sa catégorie'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'un café offert');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Choisis sa catégorie'), findsOneWidget);
    await tester.tap(sorte('Défi'));
    await tester.pumpAndSettle();
    expect(find.text('Choisis sa catégorie'), findsNothing);
    await tester.ensureVisible(find.text('Ajouter'));
    await tester.tap(find.text('Ajouter'));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text('Idée de vidéo'), findsNothing);
    expect(defi.idees.single['texte'], 'Un café offert');
    expect(yt.idees.length, 1);
    expect(find.text('Idées 2'), findsOneWidget);
    // Ouverte, elle change de catégorie d'un appui.
    await tester.tap(find.text('Un café offert'));
    await tester.pumpAndSettle();
    await tester.tap(sorte('Story'));
    await tester.pumpAndSettle();
    expect(story.idees.single['texte'], 'Un café offert');
    expect(defi.idees, isEmpty);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('ajoutée depuis le filtre d’une catégorie, elle est déjà choisie', (tester) async {
    final (_, _, story) = semaine();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: NouvelleIdee(story, genre: 'story')))),
    );
    await tester.enterText(find.byType(TextField), 'les coulisses');
    expect(tester.widget<GenresIdee>(find.byType(GenresIdee)).genre, 'story');
    await tester.pump(const Duration(seconds: 5));
  });

  test('mise de côté : ni faite, ni comptée, et décocher la tâche ne la fait pas revenir', () {
    final t = example(), jour = DateTime.now();
    t.meta['idees'][1]['trame'] = {'these': 'Un point'};
    t.prevoir(jour, ['B']);
    expect(t.themesOn(jour), ['B']);
    store.tasks.clear();
    store.add(t);
    final revenir = rangerIdee(t, t.ideeDe('B'));
    final b = t.ideeDe('B');
    expect((b['etat'], b['realiseeLe'], b['rangeeLe']), ('faite', null, ymd(jour)));
    expect(t.themesOn(jour), isEmpty);
    expect(store.isDone(t), isFalse);
    t.avancerIdee(ymd(jour), true, false);
    expect(t.archivees.map((i) => i['texte']), ['B']);
    revenir();
    expect(t.ideeDe('B'), {'texte': 'B', 'etat': 'reserve', 'trame': {'these': 'Un point'}});
    expect(t.themesOn(jour), ['B']);
    // Faite, elle ressort des archives ; « Annuler » lui rend son jour.
    t.archiverIdee('B', '2026-12-28');
    final refaire = rangerIdee(t, t.ideeDe('B'));
    expect(t.ideeDe('B')['etat'], 'reserve');
    refaire();
    expect(t.ideeDe('B')['realiseeLe'], '2026-12-28');
  });

  testWidgets('les filtres : le format, puis la sorte de short, puis les archives', (tester) async {
    tester.view.physicalSize = const Size(411 * 3, 914 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (_, defi, story) = semaine();
    final face = sortie('📱 Face cam libre', 'face', rank: 9)..meta['compte'] = 'vidéos';
    store.add(face);
    defi.ajouterIdee('Un défi');
    story.ajouterIdee('Une story');
    face.ajouterIdee('Une face cam');
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CarnetIdees()))),
    );
    await tester.pumpAndSettle();
    void vues(List<String> l) {
      for (final x in ['Une trame', 'Un défi', 'Une story', 'Une face cam']) {
        expect(find.text(x), l.contains(x) ? findsOneWidget : findsNothing, reason: x);
      }
    }

    vues(['Une trame', 'Un défi', 'Une story', 'Une face cam']);
    expect(find.bySemanticsLabel('Short, 2'), findsOneWidget);
    expect(find.text('Face cam 1'), findsNothing);
    await tester.tap(find.text('Short'));
    await tester.pumpAndSettle();
    vues(['Un défi', 'Une face cam']);
    await tester.tap(find.text('Face cam 1'));
    await tester.pumpAndSettle();
    vues(['Une face cam']);
    await tester.tap(find.text('Tous'));
    await tester.pumpAndSettle();
    // Archivée d'un appui : « Annuler » prend sa place, et la suivante reste où elle est.
    final suivante = tester.getCenter(find.text('Une face cam')).dy;
    await tester.tap(find.byTooltip('Archiver').first);
    await tester.pumpAndSettle();
    vues(['Une face cam']);
    expect(find.text('Archivée'), findsOneWidget);
    expect((tester.getCenter(find.text('Une face cam')).dy - suivante).abs(), lessThan(12));
    expect(defi.archivees.single['realiseeLe'], isNull);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    vues(['Un défi', 'Une face cam']);
    await tester.tap(find.byTooltip('Archiver').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archives 1'));
    await tester.pumpAndSettle();
    vues(['Un défi']);
    await tester.tap(find.text('Story'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune idée archivée'), findsOneWidget);
    await tester.tap(find.text('Tout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remettre dans les idées'));
    await tester.pumpAndSettle();
    expect(defi.suggestions.single['texte'], 'Un défi');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('face cam : archiver depuis la fenêtre où l’on coche la décoche aussi', (tester) async {
    final t = example();
    t.meta['formatIdees'] = 'face';
    t.meta['compte'] = 'vidéos';
    await cocher(tester, t);
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pumpAndSettle();
    expect(find.text('Enregistrer · 1 pt'), findsOneWidget);
    await tester.tap(find.byTooltip('Archiver').first);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
    expect(find.text('Enregistrer · 0 pt'), findsOneWidget);
    expect(t.countOn(DateTime.now()), 0);
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();
    expect(find.text('Cette idée est dans tes archives'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('une face cam a sa trame : thèse et antithèse en puces, gardée même en fermant', (tester) async {
    tester.view.physicalSize = const Size(411 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (yt, _, _) = semaine();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CarnetIdees()))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajouter une idée'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'le silence fait peur');
    await tester.tap(find.descendant(of: find.byType(GenresIdee), matching: find.text('Face cam')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    // Ajoutée, sa trame s'ouvre : huit cases, dont « si besoin ».
    for (final c in casesTrame) {
      expect(find.text(c.nom), findsOneWidget);
    }
    Finder puce(String aide, int n) => find.widgetWithText(TextField, aide).at(n);
    await tester.enterText(find.widgetWithText(TextField, 'La question que tu poses'), 'Pourquoi combler ?');
    await tester.enterText(puce('Un argument pour', 0), 'Il rassure');
    await tester.pumpAndSettle();
    await tester.enterText(puce('Un argument pour', 1), 'Il laisse répondre');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fermer').last);
    await tester.pumpAndSettle();
    final i = yt.ideeDe('Le silence fait peur');
    expect(i['trame'], {'question': 'Pourquoi combler ?', 'these': 'Il rassure\nIl laisse répondre'});
    expect(trameDite(i), 'Trame 2/7');
    expect(find.text('Trame 2/7'), findsOneWidget);
    await tester.tap(find.text('Le silence fait peur'));
    await tester.pumpAndSettle();
    expect(find.text('Il laisse répondre'), findsOneWidget);
    expect(find.text('Il manque : besoin primaire, hook, le chat dans le four, antithèse, ma conclusion'),
        findsOneWidget);
    poserTrame(yt, 'Le silence fait peur', {for (final c in casesTrame) if (!c.siBesoin) c.cle: 'x'});
    await tester.pumpAndSettle();
    expect(find.text('Trame prête'), findsOneWidget);
    // Tout vidé, il n'en reste rien sur l'idée.
    poserTrame(yt, 'Le silence fait peur', {'hook': ' '});
    expect(yt.ideeDe('Le silence fait peur').containsKey('trame'), isFalse);
    await tester.pump(const Duration(seconds: 5));
  });
}
