import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/types.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Task videos({required int? tickedAt}) => Task.fromJson({
      'id': 'v',
      'title': 'Vidéos d\'actu',
      'meta': {'repete': 'jours', 'jours': [1, 2, 3, 4, 5, 6, 7], 'compte': 'vidéos', 'cible': 3},
      'subs': [
        {'title': 'Vidéo 1', 'done': tickedAt != null, 'doneAt': tickedAt},
        {'title': 'Vidéo 2', 'done': false},
        {'title': 'Vidéo 3', 'done': false},
        {'title': 'Vidéo 4', 'done': false},
      ],
    });

void main() {
  final now = DateTime.now();
  final yesterday = DateTime(now.year, now.month, now.day - 1, 12);

  test('la cible d\'une tâche qui compte est le nombre de ses sous-tâches', () {
    expect(videos(tickedAt: null).countGoal, 4);
    final seule = Task.fromJson({
      'id': 'm',
      'title': 'Micro-trottoir',
      'meta': {'repete': 'jours', 'compte': 'approches', 'cible': 15},
    });
    expect(seule.countGoal, 15);
  });

  test('une case cochée hier ne l\'est plus aujourd\'hui sur une tâche qui revient', () {
    final t = videos(tickedAt: yesterday.millisecondsSinceEpoch);
    expect(t.subs.first.done, isTrue);
    expect(t.subDoneOn(t.subs.first, now), isFalse);
    expect(t.subsDoneOn(now), 0);
    expect(t.subsDoneOn(yesterday), 1);
  });

  test('une case cochée aujourd\'hui compte aujourd\'hui', () {
    final t = videos(tickedAt: now.millisecondsSinceEpoch);
    expect(t.subsDoneOn(now), 1);
  });

  test('une tâche simple garde ses cases cochées d\'un jour à l\'autre', () {
    final t = Task.fromJson({
      'id': 'a',
      'title': 'Dossier',
      'subs': [
        {'title': 'Pièce 1', 'done': true, 'doneAt': yesterday.millisecondsSinceEpoch},
        {'title': 'Pièce 2', 'done': false},
      ],
    });
    expect(t.subsDoneOn(now), 1);
  });

  Task drague(Map<String, dynamic> meta) => Task.fromJson({
        'id': 'd',
        'title': 'Drague de rue',
        'domain': 'Personnel',
        'meta': {'type': 'drague', 'compte': typeUnits['drague'], ...meta},
      });

  test('la drague de rue est un type à part, à un point par approche', () {
    final t = drague({});
    expect(typeOf(t), 'drague');
    expect(t.pointsType, 'drague');
    expect(pointTypes['drague']!.$3, 1);
    expect(t.countAsk, 'Combien d\'approches');
    expect(t.countSay(1), '1 approche');
    expect(typeOrder.toSet(), taskTypes.keys.toSet());
    expect(typeShorts.keys.toSet(), taskTypes.keys.toSet());
  });

  test('le théâtre est un type à part, et une tâche Destiny sans type en est', () {
    final t = Task.fromJson({
      'id': 'th',
      'title': 'Répétition Destiny',
      'domain': 'Destiny',
      'meta': {'type': 'theatre'},
    });
    expect(typeOf(t), 'theatre');
    expect(t.pointsType, 'theatre');
    expect(pointTypes['theatre']!.$3, 1);
    expect(typeOf(Task.fromJson({'id': 'd', 'title': 'Caler la date', 'domain': 'Destiny'})),
        'theatre');
    expect(typeOf(Task.fromJson({'id': 'c', 'title': 'Monter le teaser', 'domain': 'Contenu'})),
        'video');
  });

  test('une tâche qui compte sans revenir est faite une fois son compte noté', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load(); // des préférences vides : aucun appareil relié, rien ne part
    final t = drague({});
    store.tasks.add(t);
    store.setCount(t, 3, day: yesterday);
    expect(t.status, 'done');
    expect(store.todayTasks(), isNot(contains(t)));
    expect(store.valueOn(yesterday), 3);
    final e = store.history().single;
    expect((e.day, e.count, e.points), (ymd(yesterday), 3, 3));
    // Remise à zéro : elle revient dans le To do, sans ses points.
    store.setCount(t, 0, day: yesterday);
    expect(t.status, 'todo');
    expect(store.todayTasks(), contains(t));
    expect(store.valueOn(yesterday), 0);
    store.tasks.remove(t);
  });
}
