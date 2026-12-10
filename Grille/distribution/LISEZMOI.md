# GTM · Grille : Terminal Management

GTM ouvre une seule fenêtre plein écran découpée en 3, 4 ou 6 cases. Chaque case est un vrai terminal avec Claude Code dedans. Tu fais tourner plusieurs Claude en même temps et tu vois d'un coup d'œil lequel bosse, lequel a fini et lequel attend ta réponse.

## Ce qu'il te faut

- Un Mac **Apple Silicon** (M1, M2, M3, M4...)
- **macOS 26 (Tahoe)** ou plus récent
- **Claude Code** installé et connecté. Si ce n'est pas fait, dans le Terminal :
  `curl -fsSL https://claude.ai/install.sh | bash` puis tape `claude` une fois pour te connecter.

## Installer (2 minutes)

1. Dézippe `GTM.zip` (double-clic). Tu obtiens un dossier `GTM`.
2. Ouvre l'app **Terminal** (⌘ Espace, tape « Terminal »).
3. Tape `bash ` (avec l'espace), puis **glisse le fichier `installer.sh`** du dossier GTM dans la fenêtre du Terminal, et appuie sur Entrée.
   Ça donne par exemple : `bash ~/Downloads/GTM/installer.sh`
4. GTM s'ouvre tout seul. Si macOS demande d'autoriser les notifications, dis **oui**.

Ensuite GTM est dans ton dossier `Applications` perso (`~/Applications`). Tu peux le glisser dans le Dock.

Pourquoi passer par le Terminal plutôt qu'un double-clic : l'app n'est pas signée par Apple (elle n'est pas sur l'App Store), donc macOS la bloquerait. Le script enlève ce blocage proprement.

### Ce que fait l'installeur, exactement

- Vérifie que ton Mac est compatible et que Claude Code est là.
- Copie `GTM.app` dans `~/Applications`.
- Copie deux petits scripts dans `~/.claude/hooks/` : Claude Code les appelle pour dire à GTM s'il travaille, a fini ou attend (les pastilles de couleur), et pour donner le remplissage du contexte et tes crédits.
- Ajoute ces scripts dans `~/.claude/settings.json` **sans toucher au reste**. Une sauvegarde est faite avant : `~/.claude/settings.json.avant-gtm`.
- Crée `~/.grille/projets.txt`, la liste des dossiers proposés quand tu cliques sur une case.

## Utiliser

- Au lancement : **combien de cases ?** Tape 3, 4 ou 6 (Entrée garde le dernier choix).
- **Clic sur une case** → choisis un dossier → Claude s'ouvre dedans.
  - Entrée : nouvelle conversation Claude
  - ⌘ Entrée : reprendre la dernière conversation de ce dossier (`claude -c`)
  - ⇧ Entrée : juste un terminal, sans Claude
- **Pastilles** : on voit l'état de chaque Claude (il bosse, il a fini, il attend ta réponse). Une notification arrive quand un Claude a fini ou attend.
- **Bandeau du haut** : tes crédits Claude (session de 5 h, semaine, heure de reset). Dans chaque case : la jauge de contexte de la conversation.
- **Glisser un fichier** ou coller une capture (⌘V) dans une case : Claude la reçoit.

### Raccourcis

| Touche | Action |
|---|---|
| ⌘1 à ⌘6 | aller à la case N |
| ⌘0 | aller à la case qui attend ta réponse |
| ⌘ Entrée | agrandir la case / revenir à la grille |
| ⌥ flèches | passer à la case voisine |
| ⌃ flèches | échanger deux cases |
| ⌘T | ajouter une case |
| ⌘W | fermer la case (2 fois si Claude travaille) |
| ⌘R | donner un titre à la case |
| ⌘F | chercher dans l'historique de la case |
| ⌘+ / ⌘− | taille du texte |
| ⌃⇧G | faire venir GTM depuis n'importe où |
| ⌘Q | fermer GTM **sans arrêter Claude** : au prochain lancement tout revient |
| ⌥⌘Q | tout arrêter pour de bon |

### Ajouter tes dossiers

Menu GTM → **Modifier la liste des projets…** (ou ouvre `~/.grille/projets.txt`). Une ligne par dossier :

```
~/Projets/MonClient
MonSite = ~/Projets/MonSite
```

Le nom avant le `=` est facultatif, c'est juste ce qui s'affiche.

## Si ça coince

- **« GTM est endommagé » ou « impossible d'ouvrir »** : relance l'installeur, il enlève le blocage. Sinon : `xattr -dr com.apple.quarantine ~/Applications/GTM.app`
- **Les pastilles restent grises / une alerte dit « Pastilles coupées »** : relance l'installeur. Puis ferme et rouvre les Claude déjà lancés (les réglages sont lus au démarrage de Claude).
- **Pas de jauge de contexte ni de crédits** : l'installeur a vu que tu avais déjà ta propre barre d'état Claude (`statusLine`) et l'a gardée. Pour utiliser celle de GTM, remplace dans `~/.claude/settings.json` le bloc `statusLine` par :
  ```json
  "statusLine": { "type": "command", "command": "~/.claude/hooks/grille-statusline.sh", "padding": 0, "refreshInterval": 30 }
  ```
- **Une case dit que `claude` est introuvable** : Claude Code n'est pas installé, ou pas dans ton PATH. Ouvre un Terminal normal, tape `claude` : si ça ne marche pas là non plus, réinstalle Claude Code.

## Mettre à jour

Quand tu reçois une nouvelle version : relance `installer.sh` du nouveau dossier. Tes sessions et ta liste de dossiers sont gardées.

## Désinstaller

`bash ~/Downloads/GTM/desinstaller.sh` : enlève l'app, les deux scripts et les réglages ajoutés (le reste de tes réglages Claude ne bouge pas).
