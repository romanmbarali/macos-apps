#!/bin/bash
# Désinstalle GTM et retire ses réglages de Claude Code (le reste de tes réglages ne bouge pas).
# À lancer dans le Terminal :  bash ~/Downloads/GTM/desinstaller.sh
ICI="$(cd "$(dirname "$0")" && pwd)"
echo "== Désinstallation de GTM =="
echo "Attention : ça arrête aussi les sessions Claude encore ouvertes dans les cases."
read -r -p "Continuer ? (o/n) " r; [ "$r" = o ] || exit 0

osascript -e 'quit app "GTM"' 2>/dev/null; sleep 1
tmux_gtm="$HOME/Applications/GTM.app/Contents/Resources/tmux"
[ -x "$tmux_gtm" ] && "$tmux_gtm" -L grille3 kill-server 2>/dev/null
rm -rf "$HOME/Applications/GTM.app" "/Applications/GTM.app"
osascript -l JavaScript "$ICI/reglages-claude.js" retirer "$HOME/.claude/settings.json" >/dev/null
rm -f "$HOME/.claude/hooks/grille-etat.sh" "$HOME/.claude/hooks/grille-statusline.sh"
read -r -p "Effacer aussi ~/.grille (liste de dossiers, disposition des cases) ? (o/n) " r
[ "$r" = o ] && rm -rf "$HOME/.grille"
echo "GTM est désinstallé."
