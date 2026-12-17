import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final n = DateTime.now();
  final yesterday = DateTime(n.year, n.month, n.day - 1);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Les essais se croient sur Android : pas de notifications à poser ici.
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() => store.tasks.clear());

  test('au backlog, une tâche n\'est ni dans Today ni dans To do', () {
    final t = Task(title: 'Ranger la cave', domain: 'Personnel', meta: {'type': 'admin'});
    store.add(t);
    expect(store.todayTasks(), contains(t));
    store.shelve(t, true);
    expect((t.shelved, store.todayTasks().contains(t)), (true, false));
    expect(store.backlog.where((x) => x.shelved), [t]);
    // Le soleil la met dans Today, et elle quitte le backlog.
    store.toggleToday(t);
    expect((t.shelved, Store.stays(t), store.todayTasks().contains(t)), (false, false, true));
    store.shelve(t, true);
    expect(t.pickedOn, isNull);
    // Placée : elle revient dans To do.
    store.shelve(t, false);
    expect((t.shelved, Store.stays(t), store.todayTasks().contains(t)), (false, true, true));
  });

  test('une tâche qui revient n\'est jamais au backlog', () {
    final t = Task(title: 'Lire', meta: {'type': 'admin', 'backlog': true});
    store.add(t);
    expect(t.shelved, isTrue);
    store.setRepeat(t, 'jours', days: [1, 2, 3, 4, 5, 6, 7]);
    expect((t.shelved, t.meta.containsKey('backlog')), (false, false));
  });

  test('une drague notée après coup : faite la veille, avec ses approches', () {
    final t = Task(
        title: 'Drague de rue',
        domain: 'Personnel',
        meta: {'type': 'drague', 'compte': 'approches'});
    store.addDone(t, yesterday, 10);
    expect((t.status, t.countOn(yesterday), t.doneDay(yesterday)), ('done', 10, true));
    final e = store.history(from: yesterday, to: yesterday).single;
    expect((e.task, e.day, e.count), (t, ymd(yesterday), 10));
    expect(store.history(from: n, to: n), isEmpty);
  });

  test('une tâche sans compte notée après coup : faite la veille, à midi', () {
    final t = Task(title: 'Appeler la banque', meta: {'type': 'appel'});
    store.addDone(t, yesterday);
    expect(t.status, 'done');
    expect(DateTime.fromMillisecondsSinceEpoch(t.doneAt!), DateTime(n.year, n.month, n.day - 1, 12));
    expect(store.history(from: yesterday, to: yesterday).single.task, t);
    expect(store.todayTasks(), isNot(contains(t)));
  });
}
