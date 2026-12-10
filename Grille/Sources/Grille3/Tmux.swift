import Foundation

// Chaque case tourne dans une session tmux, sur un serveur tmux à part (-L grille3).
// Grille 3 ne fait que l'afficher : si l'app plante, est quittée ou réinstallée, Claude continue,
// et au relancement chaque case se rebranche sur sa session.
// Le binaire tmux est embarqué dans l'app (compilé dans ~/Outils/tmux-build, copié par build.sh).

enum Tmux {
    static let socket = "grille3"
    static let prefixe = "g3-"
    static let conf = dossierGrille.appendingPathComponent("tmux.conf")

    static var binaire: String {
        if let b = Bundle.main.path(forResource: "tmux", ofType: nil) { return b }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Projets/Grille3/vendor/tmux").path
    }

    /// les arguments communs à toutes les commandes : notre serveur, notre réglage, UTF-8
    static var base: [String] { ["-L", socket, "-f", conf.path, "-u"] }

    /// réécrite à chaque lancement : la source de vérité, c'est ce code
    static func ecrireConf() {
        let c = """
        # Écrit par Grille 3 à chaque lancement (Tmux.swift). Ne pas modifier ici.
        set -g default-terminal "tmux-256color"
        set -as terminal-features ",xterm-256color:RGB:extkeys:clipboard:hyperlinks:usstyle:strikethrough"
        set -s escape-time 0
        set -s extended-keys on
        set -s set-clipboard on
        set -g allow-passthrough on
        set -g focus-events on
        set -g status off
        set -g mouse on
        set -g history-limit 50000
        set -g exit-empty on
        set -g window-size latest
        set -g aggressive-resize on
        # pas de touche préfixe : ⌃B reste à Claude (tâches en arrière-plan)
        set -g prefix None
        unbind C-b
        # sélection à la souris → presse-papiers du Mac
        bind -T copy-mode MouseDragEnd1Pane send -X copy-pipe-and-cancel "pbcopy"
        bind -T copy-mode-vi MouseDragEnd1Pane send -X copy-pipe-and-cancel "pbcopy"
        bind -T copy-mode Escape send -X cancel
        # couleurs du canyon
        set -g mode-style "bg=#CC5C26,fg=#F5E0C7"
        set -g copy-mode-match-style "bg=#94361A,fg=#F5E0C7"
        set -g copy-mode-current-match-style "bg=#E8994A,fg=#210F0A"
        set -g message-style "bg=#210F0A,fg=#E8994A"
        """
        try? FileManager.default.createDirectory(at: dossierGrille, withIntermediateDirectories: true)
        try? c.write(to: conf, atomically: true, encoding: .utf8)
        // le serveur tourne déjà (sessions gardées d'un lancement d'avant) : il relit le réglage
        lancer(["source-file", conf.path])
        nettoyerServeur()
    }

    /// lance une commande tmux et rend sa sortie (nil si elle échoue)
    @discardableResult
    static func lancer(_ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: binaire)
        p.arguments = base + args
        p.environment = environnement()
        let sortie = Pipe()
        p.standardOutput = sortie
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = sortie.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func environnement() -> [String: String] {
        var e = ProcessInfo.processInfo.environment
        e["LANG"] = e["LANG"] ?? "fr_FR.UTF-8"
        e["LC_CTYPE"] = e["LC_CTYPE"] ?? "UTF-8"
        e["COLORTERM"] = "truecolor"
        e["GRILLE"] = "3"
        e.removeValue(forKey: "TMUX")
        for k in e.keys where etrangere(k) { e.removeValue(forKey: k) }
        return e
    }

    /// variables d'une session Claude qui aurait lancé Grille (ou tmux) : elles ne doivent pas passer aux cases,
    /// sinon chaque Claude se croit « enfant » d'un autre (et n'enregistre plus ses conversations)
    static func etrangere(_ k: String) -> Bool {
        k.hasPrefix("CLAUDE") || k.hasPrefix("AI_AGENT") || k.hasPrefix("OTEL_") || k == "NoDefaultCurrentDirectoryInExePath"
    }

    /// nettoie l'environnement du serveur tmux (il garde celui du premier client qui l'a démarré)
    static func nettoyerServeur() {
        guard let env = lancer(["show-environment", "-g"]) else { return }
        for l in env.split(separator: "\n") {
            let k = String(l.split(separator: "=", maxSplits: 1).first ?? "").replacingOccurrences(of: "-", with: "")
            if etrangere(k) { lancer(["set-environment", "-g", "-u", k]) }
        }
    }

    /// les sessions Grille encore vivantes, avec leur dossier de départ
    static func sessionsVivantes() -> [(nom: String, chemin: String)] {
        guard let s = lancer(["list-sessions", "-F", "#{session_name}\t#{session_path}"]) else { return [] }
        return s.split(separator: "\n").compactMap { l in
            let c = l.split(separator: "\t", maxSplits: 1).map(String.init)
            guard c.count == 2, c[0].hasPrefix(prefixe) else { return nil }
            return (c[0], c[1])
        }
    }

    static func existe(_ nom: String) -> Bool { lancer(["has-session", "-t", "=" + nom]) != nil }

    /// le tty du panneau : c'est lui que le hook Claude voit, donc lui qui range l'état
    static func tty(_ nom: String) -> String? {
        guard let t = lancer(["display-message", "-p", "-t", "=" + nom + ":", "#{pane_tty}"]), !t.isEmpty else { return nil }
        return t.replacingOccurrences(of: "/dev/", with: "")
    }

    static func tuer(_ nom: String) { lancer(["kill-session", "-t", "=" + nom]) }

    /// ⌘F : cherche en remontant dans tout l'historique (le mode copie de tmux surligne les résultats)
    static func chercher(_ nom: String, _ texte: String, suivant: Bool) {
        let cible = "=" + nom + ":"
        if suivant, lancer(["display-message", "-p", "-t", cible, "#{pane_in_mode}"]) == "1" {
            lancer(["send-keys", "-t", cible, "-X", "search-again"])
            return
        }
        lancer(["copy-mode", "-t", cible])
        lancer(["send-keys", "-t", cible, "-X", "search-backward-text", texte])
    }

    static func quitterRecherche(_ nom: String) {
        let cible = "=" + nom + ":"
        if lancer(["display-message", "-p", "-t", cible, "#{pane_in_mode}"]) == "1" {
            lancer(["send-keys", "-t", cible, "-X", "cancel"])
        }
    }
}
