import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Une semaine fixe, loin d'aujourd'hui : lundi 4 janvier 2027 → dimanche 10.
  final mon = DateTime(2027, 1, 4), fri = DateTime(2027, 1, 8), sat = DateTime(2027, 1, 9);
  List<String> labels(DateTime d) => [for (final o in store.schedule.occs(d)) o.block.label];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
  setUp(() {
    store.schedule = Schedule(blocks: [
      Block(id: 'a-rue', week: '*', days: [1, 2, 3, 4, 5], start: 14 * 60, end: 19 * 60, label: 'Rue'),
      Block(id: 'b-rue', week: '*', days: [6], start: 14 * 60, end: 19 * 60, label: 'Rue'),
      Block(id: 'sport', week: '*', days: [1, 3, 5], start: 7 * 60, end: 8 * 60, label: 'Sport'),
    ]);
  });

  test('un bloc se corrige : jours, heures, nom, semaines', () {
    final b = store.schedule.blocks.first;
    store.saveBlock(b, label: ' Rue du soir ', start: 17 * 60, end: 19 * 60, days: [5, 1, 1], week: 'a');
    expect((b.label, b.start, b.end, b.week), ('Rue du soir', 17 * 60, 19 * 60, 'a'));
    expect(b.days, [1, 5]);
    expect(store.schedule.blocksAt, greaterThan(0));
  });

  test('retiré un jour : les autres jours, il reste ; « Annuler » le remet', () {
    final o = store.schedule.occs(fri).firstWhere((o) => o.block.label == 'Rue');
    store.skipDay(o);
    expect(labels(fri), ['Sport']);
    expect(labels(mon), ['Sport', 'Rue']);
    store.unskipDay(o);
    expect(labels(fri), ['Sport', 'Rue']);
    // Même si le dépôt a encore le retrait (synchro passée entre-temps), l'annulation tient.
    store.mergeSchedule(Schedule(moves: [
      {'key': o.key, 'toDate': '', 'toStart': 0}
    ], blocks: store.schedule.blocks.toList()));
    expect(labels(fri), ['Sport', 'Rue']);
  });

  test('tous les blocs du même nom partent d\'un coup, et reviennent', () {
    final rue = store.blocksNamed('rue ');
    expect(rue.length, 2);
    store.removeBlocks(rue.map((b) => b.id));
    expect(labels(mon), ['Sport']);
    expect(labels(sat), isEmpty);
    store.restoreBlocks(rue);
    expect(labels(mon), ['Sport', 'Rue']);
    expect(labels(sat), ['Rue']);
  });

  test('à la fusion, les blocs touchés en dernier gagnent, même face à un agenda plus récent', () {
    store.removeBlocks(store.blocksNamed('Rue').map((b) => b.id));
    final mine = store.schedule.blocksAt;
    // L'autre appareil a coché sa santé depuis (agenda plus récent), avec les anciens blocs.
    Schedule other() => Schedule(
        updatedAt: store.schedule.updatedAt + 60000,
        blocks: [
          Block(id: 'a-rue', days: [1, 2, 3, 4, 5], start: 14 * 60, end: 19 * 60, label: 'Rue'),
          Block(id: 'sport', days: [1, 3, 5], start: 7 * 60, end: 8 * 60, label: 'Sport'),
        ]);
    store.mergeSchedule(other());
    expect(labels(mon), ['Sport']);
    expect(store.schedule.blocksAt, mine);
    // Un appareil qui n'a jamais touché aux blocs garde la règle d'avant : le plus récent.
    store.schedule.blocksAt = 0;
    store.mergeSchedule(other());
    expect(labels(mon), ['Sport', 'Rue']);
  });

  test('les jours d\'un bloc se disent simplement', () {
    expect(daysSay([1, 2, 3, 4, 5]), 'lun. → ven.');
    expect(daysSay([1, 3, 5]), 'lun., mer., ven.');
    expect(daysSay([1, 2, 3, 4, 5, 6, 7]), 'tous les jours');
    expect(daysSay([6]), 'sam.');
  });
}
