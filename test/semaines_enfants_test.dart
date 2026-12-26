import 'package:bim/file_idees.dart';
import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  final samedi = DateTime(2026, 12, 26), mardi = DateTime(2026, 12, 22);
  Task defi() => Task(title: 'Défi impro', meta: {
        'repete': 'jours',
        'jours': [2, 4, 6],
        'depuis': '2026-12-01',
      });

  test('sans réglage, les semaines avec les enfants sont comme les autres', () {
    expect(defi().dueOn(samedi, kids: true), isTrue);
  });

  test('tous les jours retirés : jamais avec les enfants, comme d’habitude sans eux', () {
    final t = defi();
    t.repeatKidDays = [2, 4];
    expect(t.dueOn(samedi, kids: true), isFalse);
    expect(t.dueOn(mardi, kids: true), isTrue);
    store.flipDay(t, 2, kids: true);
    store.flipDay(t, 4, kids: true);
    expect(t.neverKids, isTrue);
    expect(t.dueOn(mardi, kids: true), isFalse);
    expect(t.dueOn(samedi, kids: true), isFalse);
    expect(t.dueOn(samedi), isTrue);
    expect(t.repeatLabel, 'mar., jeu., sam. sans les enfants, jamais avec');
    // Un jour remis : elle revient ce jour-là.
    store.flipDay(t, 4, kids: true);
    expect(t.neverKids, isFalse);
    expect(t.repeatKidDays, [4]);
    // Hors des semaines avec les enfants, il reste toujours un jour.
    for (final d in [2, 4, 6]) {
      store.flipDay(t, d);
    }
    expect(t.repeatDays, [6]);
  });

  group('le titre YouTube suit l’étape de Publier', () {
    final long = Task(title: 'YouTube long', meta: {
      'formatIdees': 'youtube',
      'titresJour': {'2': 'YouTube · écrire', '4': 'YouTube · filmer', '6': 'YouTube · monter'},
    });
    Task video(String format, List<bool> faites, {int prio = 2, String status = 'todo'}) => Task(
          title: 'Une vidéo',
          priority: prio,
          status: status,
          subs: [
            for (final (i, nom) in ['Écriture', 'Tournage', 'Plans Higgsfield', 'Montage'].indexed)
              Sub(nom, done: faites[i]),
          ],
          meta: {'video': {'id': 'S-1', 'format': format}},
        );
    const f = false, v = true;
    test('selon la vidéo en cours, sinon selon le jour', () {
      expect(titreDuJour(long, samedi, []), 'YouTube · monter');
      expect(titreDuJour(long, samedi, [video('youtube', [f, f, f, f])]), 'YouTube · écrire');
      expect(titreDuJour(long, mardi, [video('youtube', [v, f, f, f])]), 'YouTube · filmer');
      expect(titreDuJour(long, mardi, [video('youtube', [v, v, v, f])]), 'YouTube · monter');
      expect(titreDuJour(long, samedi, [video('short', [f, f, f, f])]), 'YouTube · monter');
      expect(titreDuJour(long, samedi, [video('youtube', [f, f, f, f], status: 'done')]), 'YouTube · monter');
      // Deux vidéos en cours : la plus prioritaire.
      expect(titreDuJour(long, samedi, [video('youtube', [f, f, f, f]), video('youtube', [v, f, f, f], prio: 0)]),
          'YouTube · filmer');
      expect(titreDuJour(defi(), samedi, [video('youtube', [f, f, f, f])]), 'Défi impro');
    });
  });
}
