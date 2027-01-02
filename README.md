# Bim

Organisation personnelle : une tâche à la fois, et dès qu'elle est finie, bim, la suivante.

- **Ordre du jour** : **Today** est la journée, heure par heure : les tâches et l'agenda (blocs fixes, dates, Google, rappels) ne font qu'une liste, chaque ligne à cocher, avec son heure de début à gauche et sa durée en italique près du nom (jamais son heure de fin). Un appui long prend une ligne et la pose à une autre heure ; ce qui s'y trouvait passe après, et la suite glisse tant qu'il le faut (`poser`) : jamais deux lignes à la même heure. Un rendez-vous ne bouge pas, on passe derrière. Un appui sur l'heure règle aussi la durée, et si ça compte comme du travail ; toutes les demi-heures de 6 h à 23 h 30 s'y voient d'un coup, trois heures par rangée, un point sous celles déjà prises (`HeureGrille`, `Heures.svelte`). Une ligne d'agenda qui nomme une tâche du jour lui donne son heure et s'efface. En haut de l'écran, l'heure qu'il est, à la minute près, et la date (`Horloge`, `App.svelte`) : nulle part ailleurs. Les points de la semaine sont sur l'icône Statistiques. Ce qui dure toute la journée (Jour de l'an, congés) se lit au-dessus de Today (`JourEntier`), ou à côté de son titre au bureau : rien à y faire, donc jamais dans la liste ni sur le widget. En tête de la journée, la barre des **huit heures de travail effectif** (sans le sport, le réveil, les pauses) : un avertissement et des pointillés disent ce qui manque. « Décaler » fait commencer la journée plus tard, le reste suit en contournant les rendez-vous. Le calcul est dans `lib/heures.dart` et `bureau/src/lib/heures.js`, avec les mêmes essais (`flutter test test/heures_test.dart`, `node --test bureau/heures.test.mjs`). **À venir** montre les mêmes journées, au jour choisi. Au bout de chaque ligne, un calendrier la met un autre jour, à l'heure choisie, **cette fois-là seulement** : un bloc fixe garde son créneau et ses autres jours (`schedule.moves`), une date garde en mémoire le jour d'où elle vient (`date0`, `start0`), un rappel qui revient repart à son passage suivant (`deplacer`). L'heure proposée est la sienne si la place est libre, sinon la première où elle tient. Une ligne reste basse : au bureau, la poignée de durée ne vient qu'au survol, et le rythme d'une tâche ne se lit qu'une fois ouverte. Dans une tâche ouverte, la flèche la passe à demain, et ⇄ met une autre tâche à sa place, ce jour-là seulement : on choisit parmi ce qui revient, les activités de l'agenda (la musculation) et le To do. Celle qui s'en va revient la fois d'après, ou retourne dans To do ; si l'autre était déjà dans la journée, les deux échangent leur heure (`echanger`, `remplacants`). Le même bouton est dans la fiche d'heure et dans celle d'un bloc fixe ; dans To do, le calendrier est là aussi. Son heure et son thème se choisissent dans la même fiche. **To do** : tout le reste, à faire à terme, de P0 (le plus urgent) à P3. L'entonnoir de son en-tête ouvre un filtre à cases à cocher, une par priorité avec son nombre de tâches : P0 seule au départ, puis ce qu'on a coché (« Tout » et « Aucun » en haut). Une tâche dépliée change de priorité d'un appui. Chaque bloc a son « + » en haut à droite. Celui de Today montre d'abord ce qui existe, comme ⇄ (`remplacants`), avec le nombre d'idées de chacun : on choisit la face cam, ses idées s'ouvrent, une par ligne, et on en coche autant qu'on veut. Écrire cherche dans cette liste, ou crée une tâche nouvelle. Une tâche à idées sans jours fixes (la face cam) se reprend même faite la veille, tant qu'il lui reste des idées (`seRefait`, `seReprend`) ; l'historique garde les journées passées. À droite d'une tâche ouverte, une corbeille : « Pas aujourd'hui » (ce qui revient saute ce jour, sans compter comme raté ; le reste retourne dans To do) ou « Supprimer ». La même corbeille est dans la fiche d'heure de chaque ligne ; une date de l'agenda (« Réveil ») s'y retire ce jour-là, ou avec toutes celles du même nom à venir. Elle reste dans les données, marquée `retire`, pour ne pas revenir d'un autre appareil.
- **Récap** : le bouton en haut montre tout ce qui est programmé, en deux onglets : les éphémères (leurs jours se changent d'un appui) et les persistantes (avec leur date limite).
- **Agenda** : vues Jour, Semaine, Mois et Année, semaines avec et sans enfants en couleurs, blocs fixes, dates ponctuelles, compte blocs tenus / prévus. Un appui sur un bloc ouvre sa fiche : nom, heures, jours, semaines ; on le retire un jour, on le supprime, lui ou tous ceux du même nom d'un coup (avec « Annuler »), ou on le déplace dans la semaine pour un entretien.
- **Types de tâche** : appel, vidéo, micro-trottoir, maxime, théâtre (rangé dans Destiny), drague de rue, tâche ménagère, administratif, rappel. Chacun a son icône, sa couleur et sa ligne au barème des points.
- **Genres** : rappels et événements portent une icône — appel 📞, spectacle 🎭, répétition 👥, travail 💼, médical 🩺, enfant 🧒, administratif 📄 (perso 🔔 pour un rappel). Un appel a son numéro (pris dans les contacts sur Android, appelé d'un appui) ; un événement a son adresse, qui s'ouvre dans Google Maps (« Y aller »). Le genre d'un événement part dans Google en émoji devant son nom (« 🎭 Spectacle Destiny ») ; sans émoji, quelques mots le devinent (« Répétition », « Entretien », « Dentiste »…).
- **Se mettre à jour sans passer par GitHub** (APK) : Bim lit la dernière version publiée (`releases/latest`), à l'ouverture et tous les quarts d'heure appli fermée. Plus récente, une petite notification la signale une fois, et un bandeau « Mettre à jour » la télécharge et l'installe ; une seconde notification dit quand c'est fait. L'APK n'est posé que si son empreinte est celle annoncée par GitHub, et Android refuse toute autre signature. La première fois, il faut autoriser Bim à installer ; ensuite, à partir d'Android 12, un appui suffit. Une version se publie donc avec un APK nommé `bim.apk`, une étiquette `vX.Y`, et sa nouveauté en une phrase sur la première ligne des notes : c'est elle qui s'affiche. `lib/mise_a_jour.dart`, `MiseAJour.kt`.
- **Widget Android** : sur l'écran d'accueil, les points de la semaine en pastille verte (le nombre, puis le ballon) et la journée à gauche (4/6) — ce qui est en cours et ce qui vient, avec l'heure, puis ce qui attend son heure et les retards, puis les P0 du To do (les autres priorités s'ajoutent dans les réglages), un nom court par ligne, et seulement les lignes qui tiennent entières (« + 2 » compte le reste) —, à droite (2/6) la date et le travail effectif du jour (ce qui manque aux huit heures, l'heure de fin), et en bas la santé d'hier : les cinq cases, ✓✓ / ✓ dans leur couleur, ✗ rouge pour ce qui n'a pas été tenu. Chaque moitié a son « + » : une tâche du jour, un rappel. Il se met à jour quand l'appli s'ouvre ou change, et toutes les 30 minutes.
- **Notifications (Android)** : à l'heure pile de chaque ligne de la journée encore à faire (tâche, bloc, rendez-vous, rappel), son nom et son icône, appli fermée, écran éteint ou téléphone en silencieux (l'écran s'allume, sans bruit). Elle s'efface quand la tâche est faite ou déplacée, ou quand la suivante commence ; un rappel reste jusqu'à sa coche. Pour traverser aussi un mode du téléphone qui interdit les alarmes, il faut l'accès à « Ne pas déranger » : une bande en haut de Today l'ouvre, et les réglages ont de quoi essayer. Seul le « silence total » d'Android bloque tout. Le plan des 14 jours à venir vient de `lib/alertes.dart` (`alertesDuJour`) ; `Alertes.kt` pose une alarme exacte à la fois. Tous les quarts d'heure, `Rafraichir.kt` relit les données sans ouvrir l'appli et sans rien écrire (`Store.relire`) : ce qui est coché ou déplacé sur le Mac compte aussi. Rien de tout cela dans la version web.
- **Revue** : le dimanche, blocs tenus, tâches faites, et pour chaque tâche non touchée depuis 7 jours : garder, parking ou supprimer.

Les blocs, repères et dates ponctuelles se règlent dans `backlog.json` (clé `schedule`), pas dans l'appli.

Appli Flutter (web + Android). Les données vivent dans `backlog.json`, dans un dépôt GitHub privé séparé (`<compte>/bim-data`) ; l'appli y accède avec un jeton GitHub saisi dans l'écran Synchronisation (icône nuage).

## Sur ce Mac

`bin/local.sh` construit la version en cours et la met à http://localhost:8798/, toujours la même adresse (entrée
`bim-local` de `launch.json`). Ce qui l'occupait, même ouvert par une autre session, est refermé avant. Le navigateur
garde la liaison pour cette adresse : elle se fait une seule fois. Ce sont les vraies données. Les essais se font à part, sur une copie : `bin/essai.sh`, http://127.0.0.1:8795/.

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

## Idées de vidéo

Chaque idée a sa catégorie : vlog, défi, face cam, story, micro-trottoir, impro, maxime ou YouTube. Elle se choisit en l'ajoutant, et se change en ouvrant
l'idée. C'est elle qui range : l'idée va dans la tâche de contenu qui en parle (une story dans « Story + prospects »), là où elle sera proposée le jour
venu ; sans tâche à elle (vlog, face cam), elle va chez YouTube avec son icône. Une idée prévue un jour reste dans sa tâche. Dans les données, c'est
`genre` sur l'idée (`meta.idees`) ; mêmes règles dans `lib/genres_idees.dart` et `bureau/src/lib/genres.js`.

L'ampoule de Today ouvre toutes les idées, filtrées en haut : Tout, Short, Story, Micro-trottoir, YouTube ; Short se précise ensuite (face cam, défi, impro,
vlog, maxime). Le bouton au bout de chaque ligne archive l'idée, ou la ressort des archives, avec « Annuler » à sa place. Mise de côté ainsi, elle porte
`rangeeLe` et non `realiseeLe` : elle ne compte pas comme faite. Écran : `lib/carnet_idees.dart` et `bureau/src/lib/Carnet.svelte`.

Chaque idée a sa priorité, de P0 à P4 (`priorite`, 2 par défaut), qui range la liste et la filtre ; `ordreIdee` départage deux idées de même priorité. Trois volets :
Idées, Archives (mises de côté) et Corbeille (réalisées, ou écartées avec `corbeilleLe`). On en ressort une idée telle qu'elle était, priorité comprise.

Cocher une tâche à idées (story, trame, montage, face cam…) ouvre ses idées, une ligne et une case chacune : on en coche autant qu'on en a fait, on en
écrit d'autres à la suite. **Chacune vaut les points de la tâche** : dix stories, dix points. Le nombre va dans `meta.nombres`, même si la tâche n'a pas
d'unité (`meta.compte`). Avec une unité, « Terminer sans idée » demande combien. Quand elle compte des gens (approches, conversations, participants), ses
idées ne disent pas combien : le nombre se demande après (`ideesComptent`, `ideasCount`). Écran : `lib/idees.dart` et `bureau/src/lib/Idees.svelte`.

Une face cam a toujours la même trame, que Marouane remplit : besoin primaire, question, hook, le chat dans le four (le mystère laissé ouvert), thèse et
antithèse en puces, sa conclusion, et du perso si besoin. Elle est gardée sur l'idée (`trame` : {case: texte}, un point par ligne) ; mêmes cases dans
`lib/trame.dart` et `bureau/src/lib/trame.js`.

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
