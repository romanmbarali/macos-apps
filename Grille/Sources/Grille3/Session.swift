import AppKit
import SwiftTerm

// Une session = une session tmux (où Claude tourne, dans le dossier du projet), affichée par un terminal SwiftTerm.
// Quand Claude se termine, on reste dans un shell ; quand le shell se ferme, la session tmux disparaît et la case se libère.
// Si Grille 3 se ferme, la session tmux continue : au relancement, la case s'y rebranche.

enum Mode { case nouvelle, reprendre, terminalSeul }

func modeDepuis(_ f: NSEvent.ModifierFlags) -> Mode {
    f.contains(.shift) ? .terminalSeul : (f.contains(.command) ? .reprendre : .nouvelle)
}

/// la taille du texte des terminaux (⌘+ / ⌘−), gardée d'un lancement à l'autre
var taillePolice: CGFloat {
    get { let t = UserDefaults.standard.double(forKey: "taillePolice"); return t > 0 ? t : 12.5 }
    set { UserDefaults.standard.set(Double(newValue), forKey: "taillePolice") }
}

func policeTerminal() -> NSFont { NSFont.monospacedSystemFont(ofSize: taillePolice, weight: .regular) }

/// Le terminal d'une case. Il accepte les fichiers qu'on glisse dessus ou qu'on colle (captures d'écran, images, dossiers) :
/// comme Terminal, il tape leur chemin, et Claude reconnaît l'image.
final class TerminalCase: LocalProcessTerminalView {
    /// prévient la case qu'un fichier la survole (pour l'allumer)
    var survol: (Bool) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
                                + [.png, .tiff])
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Glisser un fichier

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { survol(true); return .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingExited(_ sender: NSDraggingInfo?) { survol(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { survol(false) }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        survol(false)
        let pb = sender.draggingPasteboard
        window?.makeFirstResponder(self)
        NSApp.activate()

        // 1. de vrais fichiers (Finder, bureau…)
        if let urls = Self.fichiers(pb) { taper(urls); return true }
        // 2. des fichiers « promis » (la vignette de capture d'écran, Photos, Safari…)
        if let promesses = pb.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver], !promesses.isEmpty {
            var recus: [URL] = []
            let groupe = DispatchGroup()
            for p in promesses {
                groupe.enter()
                p.receivePromisedFiles(atDestination: Self.dossierDepots(), options: [:], operationQueue: .main) { url, erreur in
                    if erreur == nil { recus.append(url) }
                    groupe.leave()
                }
            }
            groupe.notify(queue: .main) { [weak self] in self?.taper(recus) }
            return true
        }
        // 3. une image brute, sans fichier : on l'enregistre
        if let url = Self.enregistrerImage(pb) { taper([url]); return true }
        return false
    }

    // MARK: Coller (⌘V)

    /// un fichier copié dans le Finder → son chemin ; une capture dans le presse-papiers (⌃⇧⌘4) → enregistrée, puis son chemin ;
    /// sinon, le collage normal du texte
    override func paste(_ sender: Any) {
        let pb = NSPasteboard.general
        if let urls = Self.fichiers(pb) { taper(urls); return }
        if pb.string(forType: .string) == nil, let url = Self.enregistrerImage(pb) { taper([url]); return }
        super.paste(sender)
    }

    // MARK: Outils

    private func taper(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        pasteText(urls.map { Self.echapper($0.path) }.joined(separator: " ") + " ")
    }

    static func fichiers(_ pb: NSPasteboard) -> [URL]? {
        guard let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return nil }
        return urls
    }

    static func enregistrerImage(_ pb: NSPasteboard) -> URL? {
        let data = pb.data(forType: .png) ?? pb.data(forType: .tiff).flatMap {
            NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:])
        }
        guard let png = data else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'à' HH.mm.ss"
        let url = dossierDepots().appendingPathComponent("Image \(f.string(from: Date())).png")
        return (try? png.write(to: url)) != nil ? url : nil
    }

    /// même échappement que Terminal : un antislash devant les espaces et les caractères spéciaux du shell
    static func echapper(_ chemin: String) -> String {
        let speciaux = Set(" \\'\"()[]{}<>&;|*?!$#`~=,".unicodeScalars)
        var r = ""
        for u in chemin.unicodeScalars {
            if speciaux.contains(u) || u.properties.isWhitespace { r += "\\" }
            r.unicodeScalars.append(u)
        }
        return r
    }

    static func dossierDepots() -> URL {
        let d = dossierGrille.appendingPathComponent("depots")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
}

/// les titres perso des cases, rangés par session tmux (ils survivent à ⌘Q)
@MainActor
enum Titres {
    static let fichier = dossierGrille.appendingPathComponent("grille3-titres.json")
    static var tous: [String: String] = (try? Data(contentsOf: fichier))
        .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    static func ecrire(_ nom: String, _ titre: String) {
        tous[nom] = titre.isEmpty ? nil : titre
        if let d = try? JSONEncoder().encode(tous) { try? d.write(to: fichier, options: .atomic) }
    }
}

@MainActor
final class Session: NSObject, ObservableObject, LocalProcessTerminalViewDelegate {
    let id = UUID()
    let projet: Projet
    /// le nom de la session tmux (g3-…)
    let nom: String
    let vue: TerminalCase
    @Published var tty = ""
    @Published var etat: Etat?
    /// le remplissage du contexte de la conv (barre d'état de Claude)
    @Published var contexte: Contexte?
    @Published var titre = ""
    /// le titre perso de la case (ce que fait ce terminal), écrit par Roman
    @Published var note = "" { didSet { if note != oldValue { Titres.ecrire(nom, note) } } }
    /// un fichier survole la case
    @Published var depot = false
    var termine: (Session) -> Void = { _ in }
    private var fermee = false
    private var detachee = false
    private var rebranchements = 0

    /// `nom` donné : on se rebranche sur une session tmux qui tourne déjà
    init(projet: Projet, mode: Mode, nom: String? = nil) {
        self.projet = projet
        self.nom = nom ?? Tmux.prefixe + String(UUID().uuidString.prefix(8)).lowercased()
        vue = TerminalCase(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
        super.init()
        note = Titres.tous[self.nom] ?? ""
        habiller()
        vue.processDelegate = self
        vue.survol = { [weak self] dessus in self?.depot = dessus }
        brancher(mode)
        lireTTY()
    }

    /// lance le client tmux dans le terminal : crée la session, ou s'y rattache si elle existe (-A)
    private func brancher(_ mode: Mode) {
        let shell = "/bin/zsh"
        let commande: [String]
        switch mode {
        case .terminalSeul: commande = [shell, "-l", "-i"]
        case .nouvelle:     commande = [shell, "-l", "-i", "-c", "claude; exec \(shell) -l -i"]
        case .reprendre:    commande = [shell, "-l", "-i", "-c", "claude -c; exec \(shell) -l -i"]
        }
        var e = Tmux.environnement(); e["TERM"] = "xterm-256color"
        let env = e.map { "\($0.key)=\($0.value)" }
        vue.startProcess(executable: Tmux.binaire,
                         args: Tmux.base + ["new-session", "-A", "-s", nom, "-c", projet.chemin] + commande,
                         environment: env, currentDirectory: projet.chemin)
    }

    private func habiller() {
        vue.font = policeTerminal()
        vue.nativeForegroundColor = Canyon.sable
        vue.nativeBackgroundColor = Canyon.ombre
        vue.backgroundOpacity = 0          // le verre de la case se voit derrière le texte
        vue.caretColor = Canyon.ocre
        vue.selectedTextBackgroundColor = Canyon.terre.withAlphaComponent(0.55)
        vue.optionAsMetaKey = false        // clavier français : ⌥ sert à taper @ | [ ] { }
    }

    func appliquerPolice() { vue.font = policeTerminal() }

    /// le tty du panneau tmux : c'est lui que le hook Claude utilise pour ranger son état.
    /// La session met un instant à naître, donc on réessaie quelques fois.
    private func lireTTY(essai: Int = 0) {
        if let t = Tmux.tty(nom) { tty = t; return }
        guard essai < 25 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.lireTTY(essai: essai + 1) }
    }

    /// ⌘W / × : ferme vraiment la session (tmux envoie SIGHUP au shell et à Claude)
    func fermer() {
        fermee = true
        Titres.ecrire(nom, "")
        Tmux.tuer(nom)
        if !tty.isEmpty { try? FileManager.default.removeItem(at: dossierEtats.appendingPathComponent(tty)); try? FileManager.default.removeItem(at: dossierInfos.appendingPathComponent(tty + ".json")) }
        termine(self)   // la case se libère tout de suite
    }

    /// Grille 3 se ferme : on ne coupe que l'affichage, la session tmux continue
    func detacher() {
        fermee = true; detachee = true
        let pid = vue.process.shellPid
        if pid > 0 { kill(pid, SIGHUP) }
    }

    func chercher(_ texte: String, suivant: Bool) { Tmux.chercher(nom, texte, suivant: suivant) }
    func quitterRecherche() { Tmux.quitterRecherche(nom) }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) { titre = title }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        if detachee { return }   // Grille se ferme : la session tmux et son état restent
        // le client tmux s'est arrêté mais la session vit encore (client tué, souci passager) : on se rebranche
        if !fermee, Tmux.existe(nom), rebranchements < 5 {
            rebranchements += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.brancher(.nouvelle) }
            return
        }
        if !tty.isEmpty { try? FileManager.default.removeItem(at: dossierEtats.appendingPathComponent(tty)); try? FileManager.default.removeItem(at: dossierInfos.appendingPathComponent(tty + ".json")) }
        termine(self)
    }
}
