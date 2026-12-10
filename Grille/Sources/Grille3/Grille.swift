import AppKit
import UserNotifications

// L'état de la grille : 6 cases (3×2), chacune vide ou occupée par une session.

/// 6 cases au plus ; Roman choisit 3, 4 ou 6 au lancement, et peut en ajouter en route
let nbMax = 6
let taillesPossibles = [3, 4, 6]

@MainActor
final class Grille: ObservableObject {
    @Published var cases: [Session?] = Array(repeating: nil, count: nbMax) { didSet { sauver() } }
    /// le nombre de cases affichées : 3 (3×1), 4 (2×2) ou 6 (3×2)
    @Published var taille: Int = { let t = UserDefaults.standard.integer(forKey: "taille"); return taillesPossibles.contains(t) ? t : 6 }() {
        didSet { UserDefaults.standard.set(taille, forKey: "taille") }
    }
    /// l'écran de départ « combien de cases ? »
    @Published var choixTaille = true
    var colonnes: Int { taille == 4 ? 2 : 3 }
    var lignes: Int { taille == 3 ? 1 : 2 }
    var nbCases: Int { taille }
    /// les sessions déjà ouvertes : on ne peut pas descendre sous ce nombre de cases
    var minimumTaille: Int { (cases.lastIndex { $0 != nil } ?? -1) + 1 }
    /// le contexte de chaque conv (par tty) et les crédits du compte, lus dans ~/.grille/infos
    @Published var credits: Credits?
    @Published var focus = 0
    @Published var zoom: Int?
    /// la case qui affiche le sélecteur de projet
    @Published var choix: Int? { didSet { if choix != nil { tous = listeProjets(); recherche = "" } } }
    @Published var recherche = "" { didSet { selection = 0 } }
    @Published var selection = 0
    /// ⌘W appuyé une fois sur cette case : on attend la confirmation
    @Published var aFermer: Int?
    /// la case dont on écrit le titre perso (⌘R ou clic dans l'en-tête)
    @Published var titreEdite: Int?
    @Published var texteTitre = ""
    var tous: [Projet] = []
    weak var fenetre: NSWindow?

    // glisser-déposer d'une session vers une autre case
    @Published var glisse: Int?
    @Published var decalage: CGSize = .zero
    @Published var cible: Int?
    /// les cadres des cases (repère « grille »), mis à jour par la vue
    var cadres: [CGRect] = []

    private var vus: [String: String] = [:]   // dernier état connu par tty

    /// ⌘F : la case où on cherche, et le texte cherché
    @Published var cherche: Int?
    @Published var texteCherche = ""
    /// les pastilles ne peuvent pas marcher (hooks Claude absents) : on le dit dans la barre
    @Published var alerteHooks: String?
    /// Grille se ferme : on n'écrit plus la disposition (les cases se vident en partant)
    var quitte = false

    var filtres: [Projet] { filtrer(tous, recherche) }

    // MARK: Ouvrir, fermer

    func ouvrir(_ p: Projet, _ mode: Mode, dans i: Int) {
        noterRecent(p.chemin)
        let s = Session(projet: p, mode: mode)
        s.termine = { [weak self] s in self?.liberer(s) }
        cases[i] = s
        choix = nil
        focus = i
        DispatchQueue.main.async { self.fenetre?.makeFirstResponder(s.vue) }
    }

    func validerChoix(_ mode: Mode) {
        guard let i = choix else { return }
        let f = filtres
        guard f.indices.contains(selection) else { NSSound.beep(); return }
        ouvrir(f[selection], mode, dans: i)
    }

    func bouger(_ d: Int) {
        let n = filtres.count
        guard n > 0 else { return }
        selection = min(max(selection + d, 0), n - 1)
    }

    private func liberer(_ s: Session) {
        guard !quitte, let i = cases.firstIndex(where: { $0 === s }) else { return }
        cases[i] = nil
        if zoom == i { zoom = nil }
        if aFermer == i { aFermer = nil }
        if cherche == i { cherche = nil }
        if titreEdite == i { titreEdite = nil }
        if focus == i { aller(occupeeLaPlusProche(de: i) ?? i) }
    }

    /// ⌘W : ferme la case (deux fois si Claude bosse encore)
    func demanderFermeture(_ i: Int) {
        if choix == i { choix = nil; return }
        guard let s = cases[i] else { return }
        // un seul ⌘W suffit, sauf si Claude est en plein travail : là on demande de confirmer
        if aFermer == i || s.etat?.etat != "bosse" { aFermer = nil; s.fermer(); return }
        aFermer = i
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if self?.aFermer == i { self?.aFermer = nil } }
    }

    func fermerTout() { cases.compactMap { $0 }.forEach { $0.fermer() } }

    /// on quitte Grille : les sessions tmux continuent, on garde où elles étaient
    func detacherTout() {
        sauver()
        quitte = true
        cases.compactMap { $0 }.forEach { $0.detacher() }
    }

    // MARK: Garder la disposition

    private static let fichierCases = dossierGrille.appendingPathComponent("grille3-cases.json")

    private func sauver() {
        guard !quitte else { return }
        let noms = cases.map { $0?.nom ?? "" }
        if let d = try? JSONEncoder().encode(noms) { try? d.write(to: Self.fichierCases, options: .atomic) }
    }

    /// au lancement : chaque session tmux encore vivante retrouve sa case (les autres prennent les cases libres)
    func restaurer() {
        let vivantes = Tmux.sessionsVivantes()
        guard !vivantes.isEmpty else { return }
        let noms = (try? Data(contentsOf: Self.fichierCases)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
        var nouvelles = cases
        var placees = Set<String>()
        func session(_ v: (nom: String, chemin: String)) -> Session {
            let p = tous.first { $0.chemin == v.chemin } ?? listeProjets().first { $0.chemin == v.chemin }
                ?? Projet(chemin: v.chemin, nom: nomAffiche(v.chemin))
            let s = Session(projet: p, mode: .nouvelle, nom: v.nom)
            s.termine = { [weak self] s in self?.liberer(s) }
            return s
        }
        for (i, n) in noms.prefix(nbMax).enumerated() where !n.isEmpty {
            if let v = vivantes.first(where: { $0.nom == n }) { nouvelles[i] = session(v); placees.insert(n) }
        }
        for v in vivantes where !placees.contains(v.nom) {
            guard let i = nouvelles.firstIndex(where: { $0 == nil }) else { break }
            nouvelles[i] = session(v)
        }
        cases = nouvelles
        if let i = cases.firstIndex(where: { $0 != nil }) { focus = i }
        if taille < minimumTaille { taille = taillesPossibles.first { $0 >= minimumTaille } ?? nbMax }
    }

    // MARK: Nombre de cases (3, 4 ou 6)

    /// passe à `t` cases ; on peut toujours grandir, et rétrécir seulement si les cases qui disparaissent sont vides
    func changerTaille(cases t: Int) {
        guard taillesPossibles.contains(t), t >= minimumTaille else { NSSound.beep(); return }
        if let z = zoom, z >= t { zoom = nil }
        if let c = choix, c >= t { choix = nil }
        taille = t
        if focus >= t { focus = 0 }
    }

    /// l'écran de départ : on valide le nombre de cases, et on entre dans la grille
    func validerTaille(_ t: Int) {
        guard t >= minimumTaille else { NSSound.beep(); return }
        changerTaille(cases: t)
        choixTaille = false
        DispatchQueue.main.async { self.aller(self.cases.prefix(self.nbCases).firstIndex { $0 != nil } ?? self.focus) }
    }

    // MARK: Contexte des convs et crédits (barre d'état de Claude, voir Infos.swift)

    func rafraichirInfos() {
        let (ctx, cr) = Infos.lire()
        for s in cases.compactMap({ $0 }) where !s.tty.isEmpty {
            let c = ctx[s.tty]
            if s.contexte != c { s.contexte = c }
        }
        if credits != cr { credits = cr }
    }

    // MARK: Titre perso d'une case

    func editerTitre(_ i: Int) {
        guard let s = cases[i] else { NSSound.beep(); return }
        texteTitre = s.note
        focus = i
        fenetre?.makeFirstResponder(nil)   // le terminal lâche le clavier, le champ le prend
        titreEdite = i
    }

    /// garde le texte tapé, sans toucher au clavier
    func enregistrerTitre() {
        guard let i = titreEdite else { return }
        cases[i]?.note = texteTitre.trimmingCharacters(in: .whitespacesAndNewlines)
        titreEdite = nil
    }

    func validerTitre() {
        let i = titreEdite
        enregistrerTitre()
        if let i, let s = cases[i] { DispatchQueue.main.async { self.fenetre?.makeFirstResponder(s.vue) } }
    }

    func annulerTitre() {
        guard let i = titreEdite else { return }
        titreEdite = nil
        if let s = cases[i] { fenetre?.makeFirstResponder(s.vue) }
    }

    // MARK: Taille du texte (⌘+ / ⌘−)

    func changerTaille(_ d: CGFloat) {
        let t = min(max(taillePolice + d, 9), 26)
        guard t != taillePolice else { NSSound.beep(); return }
        taillePolice = t
        cases.compactMap { $0 }.forEach { $0.appliquerPolice() }
    }

    // MARK: Chercher (⌘F)

    func ouvrirRecherche() {
        guard cases[focus] != nil else { NSSound.beep(); return }
        cherche = focus
    }

    func lancerRecherche() {
        guard let i = cherche, let s = cases[i], !texteCherche.isEmpty else { return }
        s.chercher(texteCherche, suivant: false)
    }

    func rechercheSuivante() {
        guard let i = cherche, let s = cases[i], !texteCherche.isEmpty else { return }
        s.chercher(texteCherche, suivant: true)
    }

    private var dernierCherche = ""

    /// ↩ : un nouveau texte lance la recherche, le même passe au résultat précédent (plus haut)
    func validerRecherche() {
        guard cherche != nil else { ouvrirRecherche(); return }
        if texteCherche != dernierCherche { dernierCherche = texteCherche; lancerRecherche() } else { rechercheSuivante() }
    }

    func fermerRecherche() {
        guard let i = cherche else { return }
        cherche = nil; dernierCherche = ""
        if let s = cases[i] { s.quitterRecherche(); fenetre?.makeFirstResponder(s.vue) }
    }

    // MARK: Les hooks Claude, sans lesquels les pastilles restent muettes

    func verifierHooks() {
        let fm = FileManager.default
        let script = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude/hooks/grille-etat.sh").path
        let reglages = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        let texte = (try? String(contentsOf: reglages, encoding: .utf8)) ?? ""
        let a: String?
        if !fm.isExecutableFile(atPath: script) { a = "Pastilles coupées : ~/.claude/hooks/grille-etat.sh manque" }
        else if !texte.contains("grille-etat.sh") { a = "Pastilles coupées : hooks absents de ~/.claude/settings.json" }
        else { a = nil }
        if alerteHooks != a { alerteHooks = a }
    }

    // MARK: Se déplacer

    func aller(_ i: Int) {
        guard (0..<nbCases).contains(i), !choixTaille else { return }
        if zoom != nil && zoom != i { zoom = i }
        focus = i
        if let s = cases[i] {
            if choix != nil { choix = nil }
            fenetre?.makeFirstResponder(s.vue)
        } else {
            enregistrerTitre()
            fenetre?.makeFirstResponder(nil)
            choix = i
        }
    }

    /// après un clic : la case dont le terminal a pris le clavier devient la case active
    func suivreFocus() {
        guard let r = fenetre?.firstResponder as? NSView,
              let i = cases.firstIndex(where: { $0 != nil && r.isDescendant(of: $0!.vue) }) else { return }
        if titreEdite != nil { enregistrerTitre() }
        if focus != i { focus = i }
        if choix != nil { choix = nil }
    }

    func nouvelle() {
        if let i = cases.prefix(nbCases).firstIndex(where: { $0 == nil }) { zoom = nil; aller(i) }
        else if let t = taillesPossibles.first(where: { $0 > taille }) { changerTaille(cases: t); nouvelle() }   // plus de place : la grille grandit
        else { NSSound.beep() }
    }

    func basculerZoom() {
        guard cases[focus] != nil else { return }
        zoom = zoom == nil ? focus : nil
        if let s = cases[focus] { fenetre?.makeFirstResponder(s.vue) }
    }

    enum Sens { case gauche, droite, haut, bas }

    private func voisine(_ i: Int, _ sens: Sens) -> Int? {
        let (l, c) = (i / colonnes, i % colonnes)
        switch sens {
        case .gauche: return c > 0 ? i - 1 : nil
        case .droite: return c < colonnes - 1 ? i + 1 : nil
        case .haut:   return l > 0 ? i - colonnes : nil
        case .bas:    return l < lignes - 1 ? i + colonnes : nil
        }
    }

    func deplacerFocus(_ sens: Sens) {
        if let v = voisine(focus, sens) { aller(v) } else { NSSound.beep() }
    }

    /// échange la case active avec sa voisine (la session suit)
    func echanger(_ sens: Sens) {
        guard let v = voisine(focus, sens) else { NSSound.beep(); return }
        enregistrerTitre()
        cases.swapAt(focus, v)
        focus = v
        if let s = cases[v] { DispatchQueue.main.async { self.fenetre?.makeFirstResponder(s.vue) } }
    }

    // MARK: Glisser-déposer

    func glisser(_ i: Int, de translation: CGSize, a point: CGPoint) {
        guard zoom == nil, cases[i] != nil else { return }
        if glisse != i { enregistrerTitre(); glisse = i; focus = i; choix = nil }
        decalage = translation
        let c = cadres.firstIndex { $0.contains(point) }
        cible = c == i ? nil : c
    }

    /// lâchée sur une autre case : les deux échangent leur place (ou la session part dans la case vide)
    func deposer() {
        guard let i = glisse else { return }
        if let c = cible {
            if choix == c { choix = nil }
            cases.swapAt(i, c)
            focus = c
            if let s = cases[c] { DispatchQueue.main.async { self.fenetre?.makeFirstResponder(s.vue) } }
        }
        glisse = nil; cible = nil; decalage = .zero
    }

    private func occupeeLaPlusProche(de i: Int) -> Int? {
        cases.indices.filter { cases[$0] != nil }.min { abs($0 - i) < abs($1 - i) }
    }

    /// ⌘0 : la session qui t'attend (une question d'abord, puis celles qui ont fini)
    func allerALAttente() {
        let attend = cases.indices.filter { cases[$0]?.etat?.etat == "attend" }
        let fini = cases.indices.filter { cases[$0]?.etat?.etat == "fini" && $0 != focus }
        guard let i = (attend + fini).first else { NSSound.beep(); return }
        aller(i)
    }

    // MARK: États de Claude (relus dès qu'un hook écrit, voir Veille.swift)

    func rafraichir() {
        let etats = lireEtats()
        for (i, s) in cases.enumerated() {
            guard let s, !s.tty.isEmpty else { continue }
            let e = etats[s.tty]
            if s.etat != e { s.etat = e }
            let avant = vus[s.tty]
            vus[s.tty] = e?.etat
            guard let e, let avant, avant != e.etat, e.etat == "attend" || e.etat == "fini" else { continue }
            let sousLesYeux = NSApp.isActive && focus == i && (zoom == nil || zoom == i)
            if !sousLesYeux { prevenir(i, s, e) }
        }
        let enAttente = cases.compactMap { $0?.etat?.etat }.filter { $0 == "attend" }.count
        NSApp.dockTile.badgeLabel = enAttente > 0 ? "\(enAttente)" : nil
    }

    private func prevenir(_ i: Int, _ s: Session, _ e: Etat) {
        NSSound(named: e.etat == "attend" ? "Ping" : "Glass")?.play()
        guard !NSApp.isActive else { return }   // dans l'app, la case qui s'allume suffit
        let c = UNMutableNotificationContent()
        c.title = "Case \(i + 1) · \(s.projet.nom)" + (s.note.isEmpty ? "" : " · \(s.note)")
        c.body = e.etat == "attend" ? (e.message.isEmpty ? "Attend ta réponse" : e.message) : "Terminé, à toi de jouer"
        c.userInfo = ["case": i]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "grille3-\(s.tty)", content: c, trigger: nil))
    }
}
