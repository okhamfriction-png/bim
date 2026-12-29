# Bim

Organisation personnelle : une tâche à la fois, et dès qu'elle est finie, bim, la suivante.

- **Ordre du jour** : l'agenda du jour, puis deux boîtes qui se referment. **Today** : ce qui revient ce jour-là, les appels, les échéances du jour, et ce qu'on y met soi-même. **To do** : tout le reste, à faire à terme, de P0 (le plus urgent) à P3. L'entonnoir de son en-tête ouvre un filtre à cases à cocher, une par priorité avec son nombre de tâches : P0 seule au départ, puis ce qu'on a coché (« Tout » et « Aucun » en haut). Une tâche dépliée change de priorité d'un appui. Chaque bloc a son « + » en haut à droite : un rappel dans l'agenda, une tâche du jour dans Today, une tâche à terme dans To do ; l'historique garde les journées passées. À droite d'une tâche ouverte, une corbeille : « Pas aujourd'hui » (ce qui revient saute ce jour, sans compter comme raté ; le reste retourne dans To do) ou « Supprimer ».
- **Récap** : le bouton en haut montre tout ce qui est programmé, en deux onglets : les éphémères (leurs jours se changent d'un appui) et les persistantes (avec leur date limite).
- **Agenda** : vues Jour, Semaine, Mois et Année, semaines avec et sans enfants en couleurs, blocs fixes, dates ponctuelles, compte blocs tenus / prévus. Un appui sur un bloc ouvre sa fiche : nom, heures, jours, semaines ; on le retire un jour, on le supprime, lui ou tous ceux du même nom d'un coup (avec « Annuler »), ou on le déplace dans la semaine pour un entretien.
- **Types de tâche** : appel, vidéo, micro-trottoir, maxime, théâtre (rangé dans Destiny), drague de rue, tâche ménagère, administratif, rappel. Chacun a son icône, sa couleur et sa ligne au barème des points.
- **Genres** : rappels et événements portent une icône — appel 📞, spectacle 🎭, répétition 👥, travail 💼, médical 🩺, enfant 🧒, administratif 📄 (perso 🔔 pour un rappel). Un appel a son numéro (pris dans les contacts sur Android, appelé d'un appui) ; un événement a son adresse, qui s'ouvre dans Google Maps (« Y aller »). Le genre d'un événement part dans Google en émoji devant son nom (« 🎭 Spectacle Destiny ») ; sans émoji, quelques mots le devinent (« Répétition », « Entretien », « Dentiste »…).
- **Widget Android** : sur l'écran d'accueil, les points de la semaine en pastille verte (le nombre, puis le ballon) et les tâches à gauche (4/6) — Today tel que son filtre le montre dans l'appli, puis les P0 du To do (les autres priorités s'ajoutent dans les réglages), un nom court par ligne, et seulement les lignes qui tiennent entières (« + 2 » compte le reste) —, l'agenda du jour à droite (2/6), et en bas la santé d'hier : les cinq cases, ✓✓ / ✓ dans leur couleur, ✗ rouge pour ce qui n'a pas été tenu. Chaque moitié a son « + » : une tâche du jour, un rappel. Il se met à jour quand l'appli s'ouvre ou change, et toutes les 30 minutes.
- **Revue** : le dimanche, blocs tenus, tâches faites, et pour chaque tâche non touchée depuis 7 jours : garder, parking ou supprimer.

Les blocs, repères et dates ponctuelles se règlent dans `backlog.json` (clé `schedule`), pas dans l'appli.

Appli Flutter (web + Android). Les données vivent dans `backlog.json`, dans un dépôt GitHub privé séparé (`<compte>/bim-data`) ; l'appli y accède avec un jeton GitHub saisi dans l'écran Synchronisation (icône nuage).

## Relier un nouvel appareil

Sur un appareil déjà relié : Réglages → **Relier un autre appareil**. Bim montre un QR code, un lien
(« Envoyer le lien », « Copier le lien ») et un code court de 6 caractères, valable 15 minutes. Sur le
nouvel appareil, on scanne le QR code ou on ouvre le lien, puis on tape le code court : Bim est relié,
et le coffre de notes s'ouvre avec son code habituel. Sans lien, Réglages → Relier avec un code de liaison.

Le lien porte dépôt et jeton chiffrés (AES-256-GCM, clé PBKDF2 tirée du code court), dans le fragment
`#relier=…` qui ne part jamais vers un serveur ; le jeton ne s'affiche nulle part. Même format côté
téléphone (`lib/liaison_code.dart`) et bureau (`bureau/src/lib/liaison.js`). Le lien voyage à part,
le code court se tape à la main.

## Agendas Google

Réglages → Agendas Google : on colle l'« adresse secrète au format iCal » de chaque agenda, autant de
comptes qu'on veut. Elles vivent dans `agendas.json` du dépôt privé. Un navigateur n'a pas le droit de
les lire : c'est un Mac qui le fait (`mcp/agent/agendas.py`, chaque minute, installé par
`mcp/agent/installer-agendas.sh`) et qui dépose les événements dans `google.json`.

Dans l'autre sens, ce qu'on ajoute, modifie ou supprime dans Bim part dans `gestes.json`. Le Mac le fait
par son Calendrier (« Bim Agenda », `mcp/agent/bim-agenda.swift`), qui le passe à Google, et répond dans
`google.json`. Il faut pour cela que les comptes Google soient dans le Calendrier de ce Mac (Réglages
Système → Comptes Internet) et une autorisation, une fois : `mcp/agent/installer-agendas.sh autoriser`.
Changer `bim-agenda.swift` la redemande. Un agenda que le Mac ne peut pas modifier reste en lecture seule.

La règle d'affichage d'un geste en attente existe en trois langages (`agendas.py`, `lib/gestes.dart`,
`bureau/src/lib/gestes.js`) et passe les mêmes cas, `mcp/essais/gestes.json` :
`/usr/bin/python3 mcp/essais/agendas_test.py`, `node mcp/essais/gestes_test.mjs`, `flutter test`.

## Vidéos de Publier

Une tâche par script de Publier, qui en commande tout : `bin/bim video --fichier etat.json` pose l'état complet d'une
vidéo (format décrit dans `cmd_video`). Rejouer le même fichier ne change rien. Ses étapes sont ses sous-tâches :
validée là-bas, une étape compte un point le jour dit ; dévalidée, le point s'en va. Rien ne se coche dans Bim, on y
choisit seulement sa priorité et son jour. L'idée d'origine quitte les idées, et y revient si le script est rangé. Une
vidéo retirée dans Bim n'est pas recréée.

Les trois langages relisent les mêmes données, `mcp/essais/video.json` : `python3 -B mcp/essais/video_test.py`,
`node --test bureau/video.test.mjs`, `flutter test`.

## Séries et rangs

Un objectif tenu sans en rater un gagne un rang : Bronze à 7 jours, Argent à 2 semaines, Or à 3, Platine à 1 mois,
Diamant à 2, Maître à 3, Champion à 6, Légende à 1 an. Les objectifs sont les cinq cases Santé, elles seules :
les tâches ont déjà leurs points. La veille se coche encore le lendemain : la série attend, puis repart de zéro. Rien n'est enregistré, tout se relit des jours cochés.

Le calcul existe en deux langages, `lib/series.dart` et `bureau/src/lib/series.js`, et passe les mêmes cas,
`mcp/essais/series.json` : `flutter test`, `node --test bureau/series.test.mjs`.

## Icônes

Une icône dit de quoi il s'agit : une story, une face cam, YouTube, un montage. Une seule table, `lib/icones.dart` (sujets, couleurs, règles qui
lisent le titre), sert partout ; `python3 bin/icones.py` en tire le bureau (`bureau/src/lib/icones.js`) et le widget (`ic_look_*.xml`, `Icones.kt`) :
à relancer après chaque changement, avec `python3 -m pip install fonttools` si besoin.

L'icône d'une tâche : celle choisie à la main dans sa fiche (`meta.icone`), sinon le format d'une vidéo de Publier, son type, son titre, le format de
ses idées, sa catégorie. Mêmes cas d'essai des deux côtés (`mcp/essais/icones.json`). Au bureau, `<Pastille t={tâche} />` ou `<Icone k="…" />`, jamais d'émoji.

## Installer sur Android

Télécharge l'APK : https://github.com/okhamfriction-png/bim/releases/latest/download/bim.apk

## Commande `bin/bim`

Pour ajouter des tâches depuis un terminal ou une session Claude Code (passe par `gh`) :

```bash
bin/bim add "Valider le montage du vlog" -d Contenu --source "Montage vlog rue"
bin/bim add "Rappeler le recruteur" -d Mission --call
bin/bim add "Tourner le script du jour" -d Contenu --note-file script.md
bin/bim add "Valider ce short" -d Contenu --file ~/Movies/short.mp4   # envoyé dans bim-data/media, 95 Mo max
bin/bim list
bin/bim done "valider le montage"
bin/bim rm "valider ce short"
bin/bim note "SIREN : 123 456 789" "Adresse : 1 rue de l'Exemple" --dossier "Ma société"
```

`bim note` pose des notes dans une boîte de dépôt (`depot.json`, dépôt privé). Bim les range dans le coffre, chiffrées, dès qu'il est ouvert, au
téléphone ou au bureau, puis vide la boîte. Jamais de mot de passe ni de jeton par là : la boîte n'est pas chiffrée.

Installer une appli ne rapporte aucun point (le sujet « Installation » des icônes), sauf points réglés à la main sur la tâche.

## Construire

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
flutter build apk --release
flutter build web --release --base-href /bim/
```

## Connecteur Claude (`mcp/`)

Serveur MCP distant (Streamable HTTP + OAuth) pour piloter Bim depuis claude.ai : voir
[mcp/README.md](mcp/README.md). Il écrit par `change` de `bin/bim`, comme la ligne de commande.
L'ancien `connecteur/` (Cloudflare Workers, clé dans l'adresse) est remplacé par celui-ci.
