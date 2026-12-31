#!/bin/zsh
# Bim sur ce Mac, toujours à la même adresse : http://localhost:8798/ (le bureau ; `?mobile=1` pour le téléphone).
# La liaison aux données est gardée par le navigateur pour cette adresse-là : on la fait une fois, elle reste.
#   bin/local.sh    construit cette version et la met en place ; l'entrée « bim-local » de launch.json la sert
# Aucun essai ici : ce sont les vraies données. Pour essayer, bin/essai.sh (127.0.0.1:8795).
set -e
cd "$(dirname "$0")/.."; export PATH="$HOME/development/flutter/bin:$PATH"
LA="$HOME/Library/Application Support/Bim"
flutter build web --release --output build/local-web < /dev/null | tail -1
(cd bureau && npx vite build --outDir ../build/local-web/bureau --emptyOutDir < /dev/null 2>&1 | tail -1)
mkdir -p "$LA/local"
rsync -a --delete build/local-web/ "$LA/local/"
cp bin/local.py "$LA/local.py"
rm -rf build/local-web
