import 'package:bim/models.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
