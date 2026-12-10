#!/bin/bash
# Installe GTM (Grille : Terminal Management).
# À lancer dans le Terminal :  bash ~/Downloads/GTM/installer.sh
set -e
ICI="$(cd "$(dirname "$0")" && pwd)"
vert() { printf '\033[32m%s\033[0m\n' "$1"; }
rouge() { printf '\033[31m%s\033[0m\n' "$1"; }
jaune() { printf '\033[33m%s\033[0m\n' "$1"; }

echo "== Installation de GTM =="

# 1. Le Mac est-il compatible ?
if [ "$(uname -m)" != "arm64" ]; then
  rouge "GTM ne marche que sur un Mac Apple Silicon (M1, M2, M3, M4...). Ce Mac est en $(uname -m)."; exit 1
fi
version=$(sw_vers -productVersion); majeur=${version%%.*}
if [ "$majeur" -lt 26 ]; then
  rouge "GTM demande macOS 26 (Tahoe) ou plus récent. Ce Mac est en macOS $version : fais la mise à jour d'abord."; exit 1
fi
vert "Mac compatible (Apple Silicon, macOS $version)"

# 2. Claude Code est-il installé ? (on regarde dans un shell comme celui des cases)
if "${SHELL:-/bin/zsh}" -l -i -c 'command -v claude' >/dev/null 2>&1; then
  vert "Claude Code trouvé"
else
  jaune "Claude Code n'est pas trouvé. GTM s'installe quand même, mais il te le faut :"
  jaune "   curl -fsSL https://claude.ai/install.sh | bash      puis lance une fois  claude  pour te connecter"
fi

# 3. L'app
DEST="$HOME/Applications"; mkdir -p "$DEST"
if pgrep -f "GTM.app/Contents/MacOS" >/dev/null; then
  jaune "GTM est ouvert : je le ferme (⌘Q, tes sessions Claude continuent)."
  osascript -e 'quit app "GTM"' 2>/dev/null || true; sleep 2
fi
rm -rf "$DEST/GTM.app"
cp -R "$ICI/GTM.app" "$DEST/"
xattr -dr com.apple.quarantine "$DEST/GTM.app" 2>/dev/null || true   # sinon macOS dit « app endommagée »
codesign --force --deep -s - "$DEST/GTM.app" >/dev/null 2>&1 || true
vert "App installée : $DEST/GTM.app"

# 4. Les petits scripts que Claude Code appelle (pastilles d'état + jauge de contexte)
mkdir -p "$HOME/.claude/hooks"
cp "$ICI/hooks/grille-etat.sh" "$ICI/hooks/grille-statusline.sh" "$HOME/.claude/hooks/"
chmod +x "$HOME/.claude/hooks/grille-etat.sh" "$HOME/.claude/hooks/grille-statusline.sh"
vert "Scripts copiés dans ~/.claude/hooks"

# 5. Les réglages de Claude Code (sauvegarde d'abord, on ne touche à rien d'autre)
REG="$HOME/.claude/settings.json"
[ -f "$REG" ] && cp "$REG" "$REG.avant-gtm"
note=$(osascript -l JavaScript "$ICI/reglages-claude.js" ajouter "$REG")
case "$note" in ERREUR*) rouge "$note"; exit 1;; esac
[ -n "$note" ] && jaune "$note"
vert "Réglages Claude mis à jour (sauvegarde : ~/.claude/settings.json.avant-gtm)"

# 6. La liste des dossiers proposés quand on clique sur une case
mkdir -p "$HOME/.grille"
if [ ! -f "$HOME/.grille/projets.txt" ]; then
  cat > "$HOME/.grille/projets.txt" <<'EOF'
# Les dossiers proposés quand tu cliques sur une case de GTM.
# Une ligne par dossier. Tu peux donner un nom :  Nom affiché = ~/chemin/du/dossier
~
Bureau = ~/Desktop
Documents = ~/Documents
EOF
fi
vert "Liste des dossiers : ~/.grille/projets.txt"

echo
vert "C'est installé. J'ouvre GTM."
echo "Si macOS demande d'autoriser les notifications, dis oui (c'est pour savoir quand Claude a fini)."
if [ -z "$GTM_SANS_OUVRIR" ]; then open "$DEST/GTM.app"; fi
