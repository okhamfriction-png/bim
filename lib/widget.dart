// Ce que montre le widget d'écran d'accueil : l'essentiel, lisible d'un coup d'œil. Une ligne porte déjà
// son icône : pas d'émoji en plus. Le format d'une vidéo se lit à l'icône, et son sujet dans l'appli.
import 'file_idees.dart';
import 'models.dart';

/// Un nom sans l'émoji posé devant : « 📱 Face cam » devient « Face cam ».
String sansEmoji(String nom) {
  final t = nom.replaceFirst(RegExp(r'^[^\p{L}\p{N}«"“(\[@#+]+', unicode: true), '').trim();
  return t.isEmpty ? nom.trim() : t;
}

/// Le nom de chaque tâche du widget, dans l'ordre. Une tâche qui revient, il la connaît : son premier mot
/// suffit (« 📜 Maxime · Short » se lit « Maxime »), sauf si deux tâches se confondaient.
List<String> nomsWidget(List<Task> taches, DateTime jour, Iterable<Task> toutes) {
  final entiers = [for (final t in taches) sansEmoji(titreDuJour(t, jour, toutes))];
  final courts = [
    for (final (i, t) in taches.indexed) t.repeats ? entiers[i].split(' · ').first.trim() : entiers[i],
  ];
  return [
    for (final (i, c) in courts.indexed) courts.where((x) => x == c).length > 1 ? entiers[i] : c,
  ];
}
