import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:bim/types.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  test('le genre d\'un événement : l\'émoji en tête, sinon quelques mots', () {
    final a = eventGenre('🎭 Spectacle Destiny');
    expect((a.genre, a.name, a.mark), ('spectacle', 'Spectacle Destiny', true));
    final b = eventGenre('SPECTACLE — DESTINY');
    expect((b.genre, b.name, b.mark), ('spectacle', 'SPECTACLE — DESTINY', false));
    expect(eventGenre('Répétition Destiny').genre, 'repet');
    expect(eventGenre('Appeler Emma').genre, 'appel');
    expect(eventGenre('Entretien Capgemini').genre, 'travail');
    expect(eventGenre('Dentiste').genre, 'medical');
    expect(eventGenre('Dîner chez Paul').genre, isNull);
    // Un mot au milieu d'un autre ne compte pas.
    expect(eventGenre('Interprétation').genre, isNull);
  });

  test('le nom part dans Google avec l\'émoji de son genre', () {
    expect(withGenre('Spectacle Destiny', 'spectacle'), '🎭 Spectacle Destiny');
    expect(withGenre('Dîner', null), 'Dîner');
    final back = eventGenre(withGenre('Appeler Emma', 'appel'));
    expect((back.genre, back.name), ('appel', 'Appeler Emma'));
  });

  test('un lieu est un numéro ou une adresse, et ses liens suivent', () {
    expect(isPhone('06 12 34 56 78'), isTrue);
    expect(isPhone('+33 6 12 34 56 78'), isTrue);
    expect(isPhone('8 rue Pradier, 75019 Paris'), isFalse);
    expect(isPhone('75019'), isFalse);
    expect(telUri('06 12.34-56 78').toString(), 'tel:0612345678');
    expect(mapsUri('8 rue Pradier, 75019 Paris').toString(),
        'https://www.google.com/maps/search/?api=1&query=8%20rue%20Pradier%2C%2075019%20Paris');
  });

  test('un rappel d\'appel garde son numéro ; un autre genre le perd', () {
    store.schedule = Schedule();
    final day = DateTime(2027, 1, 8);
    final e = store.saveReminder(null, 'Appeler Noémie', day, 15 * 60, genre: 'appel', tel: ' 06 12 34 56 78 ');
    expect((e['genre'], e['tel']), ('appel', '06 12 34 56 78'));
    store.saveReminder(e, 'Appeler Noémie', day, 15 * 60, genre: 'perso', tel: '');
    expect((e.containsKey('genre'), e.containsKey('tel')), (false, false));
  });
}
