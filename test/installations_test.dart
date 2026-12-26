import 'package:bim/models.dart';
import 'package:bim/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.tasks.clear();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('installer une appli ne rapporte rien, faite ou à faire', () {
    Task done(String title, [Map<String, dynamic>? meta]) =>
        Task(title: title, status: 'done', doneAt: nowMs(), meta: meta ?? {});
    final install = done('Installer Bim 2.18 sur le téléphone', {'type': 'admin'});
    store.tasks.addAll([install, done('Mettre à jour l\'appli Publier'), done('Mettre à jour mon CV'), done('Trier le garage')]);
    expect([for (final t in store.tasks) store.unitPoints(t)], [0, 0, 1, 1]);
    expect(store.valueToday, 2);
    expect(store.pointsBetween(0, nowMs() + 1), {'autre': 2});
    install.meta['points'] = 3; // réglés à la main : c'est lui qui décide
    expect(store.valueToday, 5);
  });
}
