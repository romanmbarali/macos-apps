// Ajoute (ou retire) les réglages de GTM dans ~/.claude/settings.json sans toucher au reste.
// Lancé par installer.sh / desinstaller.sh : osascript -l JavaScript reglages-claude.js ajouter|retirer <chemin settings.json>
ObjC.import('Foundation');

function run(argv) {
  const mode = argv[0], chemin = argv[1];
  const fm = $.NSFileManager.defaultManager;
  let reglages = {};
  if (fm.fileExistsAtPath(chemin)) {
    const texte = $.NSString.stringWithContentsOfFileEncodingError(chemin, $.NSUTF8StringEncoding, null).js;
    if (texte && texte.trim()) {
      try { reglages = JSON.parse(texte); }
      catch (e) { return 'ERREUR : ' + chemin + ' n est pas un JSON valide, rien n a été modifié.'; }
    }
  }

  const evenements = { Stop: 'fini', Notification: 'attend', SessionStart: 'fini',
                       UserPromptSubmit: 'bosse', PostToolUse: 'bosse', SessionEnd: 'fin' };
  const estANous = g => JSON.stringify(g).includes('grille-etat.sh');
  const notes = [];

  if (mode === 'ajouter') {
    reglages.hooks = reglages.hooks || {};
    for (const [ev, etat] of Object.entries(evenements)) {
      const liste = reglages.hooks[ev] = reglages.hooks[ev] || [];
      if (!liste.some(estANous))
        liste.push({ hooks: [{ type: 'command', command: '~/.claude/hooks/grille-etat.sh ' + etat }] });
    }
    const sl = reglages.statusLine;
    if (!sl) {
      reglages.statusLine = { type: 'command', command: '~/.claude/hooks/grille-statusline.sh', padding: 0, refreshInterval: 30 };
    } else if (!JSON.stringify(sl).includes('grille-statusline.sh')) {
      notes.push('ATTENTION : tu as déjà une barre d état Claude (statusLine), je l ai gardée. '
               + 'La jauge de contexte et les crédits ne s afficheront pas dans GTM. Voir LISEZMOI.');
    }
  } else {
    if (reglages.hooks) {
      for (const ev of Object.keys(evenements)) {
        const liste = reglages.hooks[ev];
        if (!liste) continue;
        reglages.hooks[ev] = liste.filter(g => !estANous(g));
        if (reglages.hooks[ev].length === 0) delete reglages.hooks[ev];
      }
      if (Object.keys(reglages.hooks).length === 0) delete reglages.hooks;
    }
    if (reglages.statusLine && JSON.stringify(reglages.statusLine).includes('grille-statusline.sh')) delete reglages.statusLine;
  }

  const sortie = $(JSON.stringify(reglages, null, 2) + '\n');
  sortie.writeToFileAtomicallyEncodingError(chemin, true, $.NSUTF8StringEncoding, null);
  return notes.join('\n');
}
