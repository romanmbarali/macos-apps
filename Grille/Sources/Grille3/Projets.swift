import Foundation

// La liste des projets : la même que Grille v2 (~/.grille/projets.txt), et les mêmes « récents ».

let dossierGrille = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grille")
let maison = NSHomeDirectory()
let fichierProjets = dossierGrille.appendingPathComponent("projets.txt")
let fichierRecents = dossierGrille.appendingPathComponent("recents.txt")

struct Projet: Identifiable, Hashable {
    let chemin: String
    let nom: String
    var id: String { chemin }
    /// le dossier parent, raccourci avec ~
    var detail: String {
        let p = (chemin as NSString).deletingLastPathComponent
        return p.replacingOccurrences(of: maison + "/Library/Mobile Documents/com~apple~CloudDocs", with: "iCloud")
                .replacingOccurrences(of: maison, with: "~")
    }
}

func nomAffiche(_ chemin: String) -> String {
    chemin == maison ? "Dossier perso" : (chemin as NSString).lastPathComponent
}

func listeProjets() -> [Projet] {
    let fm = FileManager.default
    var projets: [Projet] = []
    func ajouter(_ chemin: String, _ nom: String? = nil) {
        var dossier: ObjCBool = false
        guard fm.fileExists(atPath: chemin, isDirectory: &dossier), dossier.boolValue,
              !projets.contains(where: { $0.chemin == chemin }) else { return }
        projets.append(Projet(chemin: chemin, nom: nom ?? nomAffiche(chemin)))
    }
    for ligne in ((try? String(contentsOf: fichierProjets, encoding: .utf8)) ?? "~").split(separator: "\n") {
        let l = ligne.trimmingCharacters(in: .whitespaces)
        if l.isEmpty || l.hasPrefix("#") { continue }
        let morceaux = l.components(separatedBy: " = ")
        let brut = morceaux.count > 1 ? morceaux.dropFirst().joined(separator: " = ") : l
        ajouter((brut as NSString).expandingTildeInPath, morceaux.count > 1 ? morceaux[0] : nil)
    }
    // les derniers ouverts d'abord
    let recents = ((try? String(contentsOf: fichierRecents, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    return projets.enumerated().sorted { a, b in
        let ra = recents.firstIndex(of: a.element.chemin) ?? Int.max, rb = recents.firstIndex(of: b.element.chemin) ?? Int.max
        return ra != rb ? ra < rb : a.offset < b.offset
    }.map(\.element)
}

func noterRecent(_ chemin: String) {
    var r = ((try? String(contentsOf: fichierRecents, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    r.removeAll { $0 == chemin }
    r.insert(chemin, at: 0)
    try? r.prefix(40).joined(separator: "\n").write(to: fichierRecents, atomically: true, encoding: .utf8)
}

private func plier(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

/// les lettres tapées apparaissent dans l'ordre (« mch » trouve « Moshé Chad »)
private func dansLOrdre(_ q: String, _ s: String) -> Bool {
    var i = s.startIndex
    for c in q { guard let j = s[i...].firstIndex(of: c) else { return false }; i = s.index(after: j) }
    return true
}

func filtrer(_ tous: [Projet], _ recherche: String) -> [Projet] {
    let q = plier(recherche).replacingOccurrences(of: " ", with: "")
    if q.isEmpty { return tous }
    let debut = tous.filter { plier($0.nom).hasPrefix(q) }
    let dedans = tous.filter { !debut.contains($0) && plier($0.nom).contains(q) }
    let reste = tous.filter { !debut.contains($0) && !dedans.contains($0) && dansLOrdre(q, plier($0.nom + $0.detail)) }
    return debut + dedans + reste
}

// MARK: - États des sessions Claude (écrits par ~/.claude/hooks/grille-etat.sh, rangés par tty)

struct Etat: Equatable {
    var etat: String      // bosse | attend | fini
    var dossier: String
    var date: String
    var message: String
}

let dossierEtats = dossierGrille.appendingPathComponent("etats")

func lireEtats() -> [String: Etat] {
    let fm = FileManager.default
    var r: [String: Etat] = [:]
    for tty in (try? fm.contentsOfDirectory(atPath: dossierEtats.path)) ?? [] {
        guard let s = try? String(contentsOf: dossierEtats.appendingPathComponent(tty), encoding: .utf8) else { continue }
        let c = s.trimmingCharacters(in: .newlines).split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard c.count >= 3 else { continue }
        r[tty] = Etat(etat: c[0], dossier: c[1], date: c[2], message: c.count > 3 ? c[3] : "")
    }
    return r
}
