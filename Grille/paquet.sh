#!/bin/zsh
# Fabrique dist/GTM.zip à envoyer (app + installeur + LISEZMOI), sans toucher à l'app installée ici.
set -e
cd "$(dirname "$0")"
SANS_INSTALL=1 ./build.sh
rm -rf dist && mkdir -p dist/GTM/hooks
cp -R build/GTM.app dist/GTM/
cp distribution/installer.sh distribution/desinstaller.sh distribution/reglages-claude.js distribution/LISEZMOI.md dist/GTM/
cp distribution/hooks/*.sh dist/GTM/hooks/
chmod +x dist/GTM/*.sh dist/GTM/hooks/*.sh
(cd dist && ditto -c -k --sequesterRsrc --keepParent GTM GTM.zip)
echo "OK -> $PWD/dist/GTM.zip ($(du -h dist/GTM.zip | cut -f1))"
