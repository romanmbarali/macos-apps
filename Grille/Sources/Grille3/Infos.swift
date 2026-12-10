import Foundation

// Ce que Claude Code donne à sa barre d'état (contexte de la conv, crédits du compte).
// Le script ~/.claude/hooks/grille-statusline.sh le range dans ~/.grille/infos/<tty>.json.

let dossierInfos = dossierGrille.appendingPathComponent("infos")

/// le contexte d'une conversation
struct Contexte: Equatable {
    var pourcent: Int        // 0…100
    var jetons: Int          // jetons dans la fenêtre
    var taille: Int          // taille de la fenêtre
}

/// une limite du compte (5 h ou semaine)
struct Limite: Equatable {
    var pourcent: Int
    var reset: Date?
}

struct Credits: Equatable {
    var session: Limite?
    var semaine: Limite?
    var lu: Date
}

enum Infos {
    /// le contexte par tty, et les crédits pris dans le fichier le plus récent (ils valent pour tout le compte)
    static func lire() -> (contextes: [String: Contexte], credits: Credits?) {
        let fm = FileManager.default
        var ctx: [String: Contexte] = [:]
        var credits: Credits?
        var plusRecent = Date.distantPast
        for f in (try? fm.contentsOfDirectory(atPath: dossierInfos.path)) ?? [] where f.hasSuffix(".json") {
            let url = dossierInfos.appendingPathComponent(f)
            guard let d = try? Data(contentsOf: url),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
            let tty = String(f.dropLast(5))
            if let c = j["context_window"] as? [String: Any] {
                let u = c["current_usage"] as? [String: Any] ?? [:]
                let jetons = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
                    .reduce(0) { $0 + ((u[$1] as? Int) ?? 0) }
                let taille = (c["context_window_size"] as? Int) ?? 0
                let p = (c["used_percentage"] as? NSNumber)?.intValue ?? (taille > 0 ? jetons * 100 / taille : 0)
                ctx[tty] = Contexte(pourcent: p, jetons: jetons, taille: taille)
            }
            let date = ((try? fm.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date) ?? .distantPast
            if let r = j["rate_limits"] as? [String: Any], date > plusRecent {
                plusRecent = date
                credits = Credits(session: limite(r["five_hour"]), semaine: limite(r["seven_day"]), lu: date)
            }
        }
        return (ctx, credits)
    }

    private static func limite(_ v: Any?) -> Limite? {
        guard let d = v as? [String: Any], let p = (d["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
        let reset = (d["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return Limite(pourcent: Int(p.rounded()), reset: reset)
    }
}

/// « 127 k » / « 1 M »
func jetonsCourts(_ n: Int) -> String {
    n >= 1_000_000 ? String(format: n % 1_000_000 == 0 ? "%.0f M" : "%.1f M", Double(n) / 1e6)
        : n >= 1000 ? "\(n / 1000) k" : "\(n)"
}

/// « 21h00 » si c'est aujourd'hui, sinon « lun. 10h »
func heureReset(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR")
    if Calendar.current.isDateInToday(d) { f.dateFormat = "HH'h'mm" }
    else if Calendar.current.isDateInTomorrow(d) { f.dateFormat = "'demain' HH'h'mm" }
    else { f.dateFormat = "EEE HH'h'" }
    return f.string(from: d)
}
