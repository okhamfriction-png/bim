import 'dart:convert';

import 'package:bim/jours.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now();
  DateTime ago(int n, [int h = 12]) => DateTime(now.year, now.month, now.day - n, h);
  final today = ymd(now);
  const all = [1, 2, 3, 4, 5, 6, 7];

  Task videos({String? lot, DateTime? at, DateTime? ticked}) => Task.fromJson({
        'id': 'v',
        'title': 'Vidéos d\'actu',
        'updatedAt': (at ?? ago(1)).millisecondsSinceEpoch,
        'meta': {
          'type': 'video',
          'repete': 'jours',
          'jours': all,
          'depuis': ymd(ago(10)),
          'compte': 'vidéos',
          'lot': ?lot,
          if (ticked != null) 'nombres': {ymd(ticked): 1},
          if (ticked != null) 'faits': [ymd(ticked)],
        },
        'subs': [
          {
            'title': 'Vidéo 1 · actu IA',
            'done': ticked != null,
            'doneAt': ticked?.millisecondsSinceEpoch,
            'parts': {'hook': 'Le hook', 'corps': 'Le corps'},
          },
          {'title': 'Vidéo 2', 'done': false},
          {'title': 'Vidéo 3', 'done': false},
        ],
      });

  Task maxime(String lot, String text) => Task.fromJson({
        'id': 'm',
        'title': 'Maximes de rue',
        'updatedAt': ago(1).millisecondsSinceEpoch,
        'meta': {
          'type': 'maxime', 'repete': 'jours', 'jours': all, 'depuis': ymd(ago(10)),
          'compte': 'maximes', 'lot': lot, 'maxime': text,
        },
      });

  test('au changement de jour, les vidéos sont rangées et quatre vides les remplacent', () {
    final t = videos(lot: ymd(ago(1)), ticked: ago(1));
    expect(t.rollTo(now), isTrue);
    expect([for (final s in t.subs) s.title], ['Vidéo 1', 'Vidéo 2', 'Vidéo 3', 'Vidéo 4']);
    expect(t.subs.every((s) => !s.done && s.parts.isEmpty), isTrue);
    final past = t.subsOn(ago(1));
    expect(past.length, 3);
    expect(past.first.title, 'Vidéo 1 · actu IA');
    expect(past.first.parts['hook'], 'Le hook');
    expect(past.first.done, isTrue);
    expect(t.lot, today);
    expect(t.rollTo(now), isFalse, reason: 'une seule fois par jour');
  });

  test('première fois : ce qui était là vaut depuis qu\'on l\'a touché, jusqu\'à hier', () {
    final t = videos(at: ago(3));
    t.rollTo(now);
    expect(t.passe.keys, [ymd(ago(3)), ymd(ago(2)), ymd(ago(1))]);
    expect(t.subsOn(ago(4)).every((s) => s.parts.isEmpty), isTrue);
    expect(t.subs.length, 4);
  });

  test('première fois, remplies ce matin : elles restent', () {
    final t = videos(at: now);
    final was = t.updatedAt;
    t.rollTo(now);
    expect(t.subs.first.parts['hook'], 'Le hook');
    expect(t.passe, isEmpty);
    expect(t.updatedAt, was + 1);
  });

  test('deux appareils partis du même état arrivent au même', () {
    final a = videos(lot: ymd(ago(1))), b = videos(lot: ymd(ago(1)));
    a.rollTo(now);
    b.rollTo(now);
    expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
  });

  test('des vidéos jamais remplies ne prennent pas de place', () {
    final t = videos(lot: ymd(ago(2)));
    t.subs = blankVideos(4);
    t.rollTo(now);
    expect(t.passe, isEmpty);
    expect(t.subsOn(ago(2)).length, 4);
  });

  test('la maxime reste, et chaque jour retrouve la sienne', () {
    final t = maxime(ymd(ago(3)), 'La première');
    t.rollTo(ago(2));
    expect(t.meta['maxime'], 'La première');
    t.rollTo(ago(1)); // rien de changé : rien de plus à ranger
    expect(t.passe.length, 1);
    t.meta['maxime'] = 'La deuxième';
    t.rollTo(now);
    t.meta['maxime'] = 'La troisième';
    expect(t.textsOn(ago(2)).scriptText, 'La première');
    expect(t.textsOn(ago(1)).scriptText, 'La deuxième');
    expect(t.textsOn(now).scriptText, 'La troisième');
  });

  test('après deux mois, il reste les titres et les cases', () {
    final t = videos(lot: ymd(ago(1)));
    t.meta['passe'] = {
      ymd(ago(80)): {
        'subs': [
          {'title': 'Vidéo 1 · x', 'done': true, 'parts': {'corps': 'long'}}
        ]
      }
    };
    t.rollTo(now);
    expect(t.subsOn(ago(80)).single.title, 'Vidéo 1 · x');
    expect(t.subsOn(ago(80)).single.parts, isEmpty);
    expect(t.subsOn(ago(80)).single.done, isTrue);
  });

  group('dans l\'appli', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await store.load();
      store.tasks.clear();
    });

    test('l\'historique montre ce qui n\'a pas été coché, sauf aujourd\'hui', () {
      final v = videos(lot: ymd(ago(1)))..rollTo(now);
      final m = maxime(ymd(ago(1)), 'x')
        ..meta['nombres'] = {ymd(ago(1)): 6}
        ..meta['faits'] = [ymd(ago(1))];
      store.tasks.addAll([v, m]);
      final h = store.history(from: ago(1, 0), to: ago(1, 0));
      expect([for (final e in h) (e.task.id, e.kept)], [('v', false), ('m', true)]);
      expect(h.last.count, 6);
      expect(store.history(from: ago(0, 0)), isEmpty);
      // Elles sont nées il y a dix jours : rien avant.
      expect(store.history().where((e) => e.task == v).length, 10);
    });

    test('une vidéo se coche après coup, le compte du jour suit', () {
      final v = videos(lot: ymd(ago(1)))..rollTo(now);
      store.tasks.add(v);
      store.togglePastSub(v, 1, ago(1));
      expect(v.countOn(ago(1)), 1);
      expect(v.doneDay(ago(1)), isTrue);
      expect(v.subsOn(ago(1))[1].done, isTrue);
      expect(v.subsOn(ago(1)).first.parts['hook'], 'Le hook');
      expect(v.countOn(now), 0);
      store.setCount(v, 3, day: ago(1));
      expect(v.countOn(ago(1)), 3);
      store.setCount(v, 0, day: ago(1));
      expect(v.doneDay(ago(1)), isFalse);
      expect(v.subs.every((s) => !s.done), isTrue);
    });

    test('un appel passe devant, ce qui reste vient après ce qui est du jour', () {
      final a = Task(title: 'Compta'), c = Task(title: 'Appeler', call: true);
      final v = videos(lot: today);
      store.tasks.addAll([a, v, c]);
      expect([for (final t in store.todayTasks()) t.title], ['Appeler', 'Vidéos d\'actu', 'Compta']);
      expect([for (final t in store.todayTasks()) Store.stays(t)], [false, false, true]);
    });

    test('Today : ce qui presse et ce qu\'il y met ; To do : le reste', () {
      final far = Task(title: 'Plus tard', meta: {'avant': ymd(ago(-5))});
      final late = Task(title: 'En retard', meta: {'avant': ymd(ago(1))});
      final last = Task(title: 'Dernier jour', meta: {'avant': today});
      final put = Task(title: 'Choisie', pickedOn: today);
      final old = Task(title: 'Choisie hier', pickedOn: ymd(ago(1)));
      store.tasks.addAll([far, put, old, last, late]);
      List<String> box(bool stays) =>
          [for (final t in store.todayTasks()) if (Store.stays(t) == stays) t.title];
      expect(box(false), ['En retard', 'Dernier jour', 'Choisie']);
      expect(box(true), ['Plus tard', 'Choisie hier']);
      store.toggleToday(old);
      store.toggleToday(put);
      expect(box(false), ['En retard', 'Dernier jour', 'Choisie hier']);
      expect(box(true), ['Plus tard', 'Choisie']);
    });

    test('le récap : prochain passage, jours changés d\'un appui, échéance', () {
      final w = now.weekday, tomorrow = w % 7 + 1;
      final t = Task(title: 'Compta', meta: {
        'repete': 'jours',
        'jours': [w],
        'depuis': ymd(ago(10))
      });
      store.tasks.add(t);
      expect(ymd(store.nextDue(t)!), today);
      store.toggleDone(t);
      expect(ymd(store.nextDue(t)!), ymd(ago(-7)));
      store.flipDay(t, tomorrow);
      expect(ymd(store.nextDue(t)!), ymd(ago(-1)));
      store.flipDay(t, w);
      store.flipDay(t, tomorrow);
      expect(t.repeatDays, [tomorrow], reason: 'il reste toujours un jour');
      store.setRepeat(t, 'dates', dates: [ymd(ago(3))]);
      expect(store.nextDue(t), isNull);
      store.setDeadline(t, today);
      expect(t.meta['avant'], today);
      store.setDeadline(t, '');
      expect(t.meta.containsKey('avant'), isFalse);
    });
  });
}
