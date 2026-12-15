import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final today = ymd(now);
  final yesterday = DateTime(now.year, now.month, now.day - 1, 12);

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  setUp(() => store.tasks = []);

  /// Une tâche qui revient tous les jours.
  Task daily(String title, {Map<String, dynamic>? meta, List<Sub>? subs}) {
    final t = Task(
        title: title,
        subs: subs,
        meta: {
          'repete': 'jours',
          'jours': [1, 2, 3, 4, 5, 6, 7],
          'depuis': '2026-01-01',
          ...?meta,
        });
    store.add(t);
    return t;
  }

  List<String> left() => [for (final t in store.todayLeft) t.title];
  List<String> checked() => [for (final t in store.todayChecked) t.title];

  group('une tâche cochée quitte la liste du jour', () {
    test('une tâche simple', () {
      final t = Task(title: 'Faire la TVA', pickedOn: today);
      store.add(t);
      expect(left(), ['Faire la TVA']);
      store.toggleDone(t);
      expect(left(), isEmpty);
      expect(checked(), ['Faire la TVA']);
      // Décochée depuis « Fait aujourd'hui », elle revient.
      store.toggleDone(t);
      expect(left(), ['Faire la TVA']);
      expect(checked(), isEmpty);
    });

    test('une tâche qui revient, cochée pour la journée', () {
      final t = daily('Lecture');
      store.toggleDone(t);
      expect(left(), isEmpty);
      expect(checked(), ['Lecture']);
    });

    test('une tâche de « Plus tard » terminée aujourd\'hui se retrouve dans ce qui est fait', () {
      final t = Task(title: 'Vieille tâche', createdAt: yesterday.millisecondsSinceEpoch);
      store.add(t);
      expect(left(), isEmpty);
      store.toggleDone(t);
      expect(checked(), ['Vieille tâche']);
    });
  });

  group('une tâche qui compte', () {
    test('avec un objectif, elle reste tant qu\'il n\'est pas atteint', () {
      final t = daily('Micro-trottoir', meta: {'compte': 'approches', 'cible': 15});
      store.setCount(t, 1);
      expect(store.isDone(t), isFalse);
      expect(left(), ['Micro-trottoir']);
      // La journée est tenue dès la première approche : les KPI ne changent pas.
      expect(t.doneDay(now), isTrue);
      store.setCount(t, 15);
      expect(store.isDone(t), isTrue);
      expect(left(), isEmpty);
      expect(checked(), ['Micro-trottoir']);
    });

    test('sans objectif, elle part dès qu\'elle compte quelque chose', () {
      final t = daily('Maximes', meta: {'compte': 'maximes'});
      expect(store.isDone(t), isFalse);
      store.setCount(t, 1);
      expect(store.isDone(t), isTrue);
      store.setCount(t, 0);
      expect(store.isDone(t), isFalse);
    });
  });

  group('une tâche qui compte ses sous-tâches', () {
    Task videos() => daily('Vidéos d\'actu',
        meta: {'compte': 'vidéos', 'cible': 3, 'type': 'video'},
        subs: [for (var i = 1; i <= 4; i++) Sub('Vidéo $i')]);

    test('son objectif est le nombre de ses sous-tâches, pas celui de sa fiche', () {
      final t = videos();
      expect(t.ownGoal, 3);
      expect(t.countGoal, 4);
      expect(t.progress, '0/4');
    });

    test('une case cochée compte une unité, et les points suivent', () {
      final t = videos();
      final before = store.valueToday;
      store.toggleSub(t, t.subs[0]);
      expect(t.progress, '1/4');
      expect(t.countOn(now), 1);
      expect(store.valueToday - before, store.unitPoints(t));
      expect(store.isDone(t), isFalse);
      store.toggleSub(t, t.subs[0]);
      expect(t.countOn(now), 0);
      expect(t.doneDay(now), isFalse);
      expect(store.valueToday, before);
    });

    test('toutes cochées, elle quitte la liste sans jamais être close', () {
      final t = videos();
      for (final s in t.subs) {
        store.toggleSub(t, s);
      }
      expect(t.countOn(now), 4);
      expect(store.isDone(t), isTrue);
      expect(t.status, 'todo');
      expect(left(), isEmpty);
      expect(checked(), ['Vidéos d\'actu']);
    });

    test('sa case coche tout d\'un geste, puis décoche tout', () {
      final t = videos();
      store.toggleSub(t, t.subs[1]);
      store.tickAllSubs(t);
      expect(t.progress, '4/4');
      expect(t.countOn(now), 4);
      store.tickAllSubs(t);
      expect(t.progress, '0/4');
      expect(t.countOn(now), 0);
    });

    test('le lendemain, les cases de la veille sont à refaire', () {
      final t = videos();
      for (final s in t.subs) {
        s.done = true;
        s.doneAt = yesterday.millisecondsSinceEpoch;
      }
      t.meta['nombres'] = {ymd(yesterday): 4};
      t.meta['faits'] = [ymd(yesterday)];
      expect(t.progress, '0/4');
      expect(store.isDone(t), isFalse);
      expect(left(), ['Vidéos d\'actu']);
      // Recocher une vidéo la compte aujourd'hui, sans toucher au compte d'hier.
      store.toggleSub(t, t.subs[0]);
      expect(t.subDone(t.subs[0]), isTrue);
      expect(t.countOn(now), 1);
      expect(t.countOn(yesterday), 4);
    });
  });

  group('une tâche qui revient, avec des sous-tâches mais sans compte', () {
    test('toutes cochées, sa journée est faite ; une décochée, elle ne l\'est plus', () {
      final t = daily('Routine', subs: [Sub('A'), Sub('B')]);
      store.toggleSub(t, t.subs[0]);
      expect(store.isDone(t), isFalse);
      store.toggleSub(t, t.subs[1]);
      expect(store.isDone(t), isTrue);
      expect(t.status, 'todo');
      store.toggleSub(t, t.subs[1]);
      expect(store.isDone(t), isFalse);
    });
  });

  test('une tâche simple à sous-tâches garde ses cases d\'un jour sur l\'autre', () {
    final t = Task(title: 'Dossier', pickedOn: today, subs: [Sub('A'), Sub('B')]);
    store.add(t);
    t.subs[0]
      ..done = true
      ..doneAt = yesterday.millisecondsSinceEpoch;
    expect(t.progress, '1/2');
    store.toggleSub(t, t.subs[1]);
    expect(t.status, 'done');
    expect(left(), isEmpty);
    expect(checked(), ['Dossier']);
  });
}
