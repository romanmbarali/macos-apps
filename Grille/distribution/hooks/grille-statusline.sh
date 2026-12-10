#!/bin/bash
# Barre d'état de Claude Code, détournée pour GTM :
# Claude envoie ici le contexte de la conv et les crédits (JSON sur stdin) ; on le range dans ~/.grille/infos/<tty>.json
# et GTM l affiche dans l'en-tête de la case et dans la barre du haut. Rien n'est imprimé : la ligne reste vide dans le terminal.
entree=$(cat)
p=$$; tty=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
  read -r pp t <<<"$(ps -o ppid=,tty= -p "$p" 2>/dev/null)"
  [ -z "$pp" ] && break
  if [ -n "$t" ] && [ "$t" != "??" ]; then tty=$t; break; fi
  p=$pp
done
[ -z "$tty" ] && exit 0
d="$HOME/.grille/infos"; mkdir -p "$d"
printf '%s' "$entree" > "$d/.$tty.tmp" && mv -f "$d/.$tty.tmp" "$d/$tty.json"
exit 0
