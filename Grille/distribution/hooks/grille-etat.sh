#!/bin/bash
# Usage : grille-etat.sh bosse|attend|fini|fin   (appelé par les hooks Claude Code)
# Écrit l'état de la session dans ~/.grille/etats/<tty> : GTM s en sert pour sa pastille et ses notifs.
etat=$1
entree=$(cat)

# le tty du Terminal : on remonte les processus parents jusqu'à en trouver un
p=$$; tty=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
  read -r pp t <<<"$(ps -o ppid=,tty= -p "$p" 2>/dev/null)"
  [ -z "$pp" ] && break
  if [ -n "$t" ] && [ "$t" != "??" ]; then tty=$t; break; fi
  p=$pp
done
[ -z "$tty" ] && exit 0

dir="$HOME/.grille/etats"; mkdir -p "$dir"
f="$dir/$tty"
[ "$etat" = fin ] && { rm -f "$f"; exit 0; }

message=""
if [ "$etat" = attend ]; then
  # « toujours en attente » après une réponse : rien de neuf, on garde l'état actuel
  if echo "$entree" | grep -Eq '"notification_type" *: *"idle_prompt"|waiting for your input'; then
    [ -f "$f" ] && exit 0
    etat=fini
  else
    message=$(echo "$entree" | sed -nE 's/.*"message" *: *"([^"]*)".*/\1/p' | head -1)
  fi
fi
# pas besoin de réécrire le même état à chaque outil
[ "$etat" = bosse ] && [ "$(cut -f1 "$f" 2>/dev/null)" = bosse ] && exit 0

printf '%s\t%s\t%s\t%s\n' "$etat" "${CLAUDE_PROJECT_DIR:-$PWD}" "$(date +%s)" "$message" > "$f"
exit 0
