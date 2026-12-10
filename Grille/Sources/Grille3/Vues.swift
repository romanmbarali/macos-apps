import AppKit
import SwiftUI

// L'écran de Grille 3 : le canyon en fond, 6 cases de verre, et les terminaux dedans.

let ecart: CGFloat = 14
let rayon: CGFloat = 18

extension Etat {
    var couleur: Color {
        switch etat {
        case "attend": return Color(red: 0.96, green: 0.36, blue: 0.30)
        case "bosse":  return .ocre
        case "fini":   return Color(red: 0.56, green: 0.82, blue: 0.47)
        default:       return .sable.opacity(0.4)
        }
    }
    var texte: String {
        switch etat {
        case "attend": return "t'attend"
        case "bosse":  return "bosse"
        case "fini":   return "à toi"
        default:       return etat
        }
    }
}

/// une session et la case où elle est posée
struct Placee: Identifiable {
    let i: Int
    let s: Session
    var id: UUID { s.id }
}

struct VueGrille: View {
    @ObservedObject var g: Grille

    var body: some View {
        GeometryReader { geo in
            let barre: CGFloat = 34
            let haut: CGFloat = 34   // le bandeau des crédits
            let zone = CGRect(x: ecart, y: haut, width: geo.size.width - 2 * ecart, height: geo.size.height - ecart - barre - haut)
            let cadres = Self.cadres(zone, colonnes: g.colonnes, lignes: g.lignes)
            let placees = g.cases.prefix(g.nbCases).enumerated().compactMap { i, s in s.map { Placee(i: i, s: $0) } }
            ZStack(alignment: .topLeading) {
                FondCanyon()
                // les cases libres (avec « + » ou le choix du projet)
                ForEach(0..<g.nbCases, id: \.self) { i in
                    if g.cases[i] == nil {
                        let r = cadres[i]
                        VueCaseLibre(g: g, i: i)
                            .overlay(Cible(actif: g.cible == i))
                            .frame(width: r.width, height: r.height)
                            .position(x: r.midX, y: r.midY)
                            .opacity(g.zoom == nil ? 1 : 0)
                            .allowsHitTesting(g.zoom == nil)
                    }
                }
                // les sessions : identifiées par elles-mêmes, donc elles glissent d'une case à l'autre
                ForEach(placees) { p in
                    let r = g.zoom == p.i ? zone : cadres[p.i]
                    let visible = g.zoom == nil || g.zoom == p.i
                    let tenue = g.glisse == p.i
                    VueSession(g: g, s: p.s, i: p.i)
                        .overlay(Cible(actif: g.cible == p.i))
                        .overlay(Depot(s: p.s))
                        .frame(width: r.width, height: r.height)
                        .scaleEffect(tenue ? 0.97 : (visible ? 1 : 0.94))
                        .shadow(color: .black.opacity(tenue ? 0.55 : 0), radius: 30, y: 12)
                        .position(x: r.midX, y: r.midY)
                        .offset(tenue ? g.decalage : .zero)
                        .opacity(visible ? 1 : 0)
                        .allowsHitTesting(visible)
                        .zIndex(tenue ? 3 : (g.zoom == p.i ? 2 : 1))
                        .animation(tenue ? nil : .spring(response: 0.38, dampingFraction: 0.84), value: g.decalage)
                }
                Barre(g: g)
                    .frame(width: zone.width, height: barre)
                    .position(x: geo.size.width / 2, y: geo.size.height - ecart / 2 - barre / 2)
                Bandeau(g: g)
                    .frame(width: zone.width, height: haut)
                    .position(x: geo.size.width / 2, y: haut / 2)
                if g.choixTaille {
                    ChoixTaille(g: g)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        .zIndex(10)
                        .transition(.opacity)
                }
            }
            .coordinateSpace(name: "grille")
            .onAppear { g.cadres = cadres }
            .onChange(of: geo.size) { _, _ in g.cadres = cadres }
            .onChange(of: g.taille) { _, _ in g.cadres = cadres }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: g.taille)
            .animation(.easeOut(duration: 0.2), value: g.choixTaille)
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: g.zoom)
            .animation(.spring(response: 0.38, dampingFraction: 0.84), value: g.cases.map { $0?.id })
            .animation(.easeOut(duration: 0.15), value: g.cible)
        }
        .ignoresSafeArea()
    }

    static func cadres(_ zone: CGRect, colonnes: Int, lignes: Int) -> [CGRect] {
        let l = (zone.width - ecart * CGFloat(colonnes - 1)) / CGFloat(colonnes)
        let h = (zone.height - ecart * CGFloat(lignes - 1)) / CGFloat(lignes)
        return (0..<colonnes * lignes).map { i in
            CGRect(x: zone.minX + CGFloat(i % colonnes) * (l + ecart), y: zone.minY + CGFloat(i / colonnes) * (h + ecart), width: l, height: h)
        }
    }
}

/// un fichier survole la case : elle s'allume et dit ce qui va se passer
struct Depot: View {
    @ObservedObject var s: Session
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: rayon).fill(Color.ocre.opacity(s.depot ? 0.16 : 0))
            RoundedRectangle(cornerRadius: rayon).strokeBorder(Color.ocre.opacity(s.depot ? 0.95 : 0), lineWidth: 2.5)
            if s.depot {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.doc").font(.system(size: 30, weight: .light))
                    Text("Lâche pour donner le fichier à Claude").font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(Color.sable)
                .padding(.horizontal, 22).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.ombre.opacity(0.85)))
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: s.depot)
        .allowsHitTesting(false)
    }
}

/// ⌘F : le champ de recherche, dans l'en-tête de la case
struct ChampRecherche: View {
    @ObservedObject var g: Grille
    @FocusState private var focus: Bool
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ocre)
            TextField("Chercher dans l'historique", text: $g.texteCherche)
                .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Color.sable)
                .focused($focus)
                .frame(width: 190)
            Text("↩ précédent · esc").font(.system(size: 10)).foregroundStyle(Color.sable.opacity(0.45))
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(Color.ombre.opacity(0.9)))
        .overlay(Capsule().strokeBorder(Color.ocre.opacity(0.7), lineWidth: 1))
        .onAppear { DispatchQueue.main.async { focus = true } }
    }
}

/// la case survolée pendant un glisser : elle s'allume pour montrer où la session va atterrir
struct Cible: View {
    let actif: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: rayon)
            .fill(Color.ocre.opacity(actif ? 0.14 : 0))
            .overlay(RoundedRectangle(cornerRadius: rayon).strokeBorder(Color.ocre.opacity(actif ? 0.95 : 0), lineWidth: 2.5))
            .allowsHitTesting(false)
    }
}

struct VueCaseLibre: View {
    @ObservedObject var g: Grille
    let i: Int
    var body: some View {
        if g.choix == i {
            VueChoix(g: g, i: i)
        } else {
            VueVide(i: i, actif: g.focus == i) { g.aller(i) }
        }
    }
}

// MARK: - Une case avec sa session

struct VueSession: View {
    @ObservedObject var g: Grille
    @ObservedObject var s: Session
    let i: Int
    @State private var pulse = false

    var actif: Bool { g.focus == i }
    var attend: Bool { s.etat?.etat == "attend" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ocre.opacity(0.85))
                Rectangle().fill(actif ? Color.sable : Color.ocre.opacity(0.7)).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                Text(s.projet.nom).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.sable).lineLimit(1)
                if let e = s.etat { Pastille(etat: e) }
                if let c = s.contexte { JaugeContexte(c: c) }
                // le titre perso, dans le vide du milieu de l'en-tête
                TitreCase(g: g, s: s, i: i)
                    .frame(maxWidth: .infinity)
                if g.cherche == i {
                    ChampRecherche(g: g)
                } else if g.aFermer == i {
                    Text("Claude bosse · ⌘W encore pour fermer").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ocre)
                        .transition(.opacity)
                } else if let e = s.etat, e.etat == "attend", !e.message.isEmpty {
                    Text(e.message).font(.system(size: 11)).foregroundStyle(Color.sable.opacity(0.6)).lineLimit(1).truncationMode(.tail)
                }
                Bouton(symbole: g.zoom == i ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                    g.focus = i; g.basculerZoom()
                }
                Bouton(symbole: "xmark") { g.demanderFermeture(i) }
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .contentShape(Rectangle())
            .onHover { dessus in if g.zoom == nil { dessus ? NSCursor.openHand.push() : NSCursor.pop() } }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("grille"))
                    .onChanged { v in
                        if g.glisse == nil { NSCursor.closedHand.push() }
                        g.glisser(i, de: v.translation, a: v.location)
                    }
                    .onEnded { _ in NSCursor.pop(); g.deposer() }
            )
            .onTapGesture(count: 2) { g.focus = i; g.basculerZoom() }
            .onTapGesture { g.aller(i) }

            Rectangle().fill(Color.sable.opacity(0.08)).frame(height: 1)
            TerminalHote(vue: s.vue)
                .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 8)
        }
        .background {
            RoundedRectangle(cornerRadius: rayon)
                .fill(Color.ombre.opacity(actif ? 0.80 : 0.72))
                .glassEffect(.regular, in: .rect(cornerRadius: rayon))
        }
        .clipShape(RoundedRectangle(cornerRadius: rayon))
        .overlay {
            RoundedRectangle(cornerRadius: rayon)
                .strokeBorder(attend ? (s.etat?.couleur ?? .ocre).opacity(pulse ? 0.95 : 0.35)
                              : (actif ? Color.ocre.opacity(0.75) : Color.sable.opacity(0.10)),
                              lineWidth: actif || attend ? 1.5 : 1)
        }
        .shadow(color: attend ? (s.etat?.couleur ?? .ocre).opacity(pulse ? 0.55 : 0.12) : .black.opacity(actif ? 0.45 : 0.3),
                radius: attend ? 22 : (actif ? 18 : 10))
        .animation(.easeOut(duration: 0.2), value: actif)
        .animation(.easeOut(duration: 0.2), value: g.aFermer)
        .onAppear { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

struct Pastille: View {
    let etat: Etat
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(etat.couleur).frame(width: 7, height: 7)
            Text(etat.texte).font(.system(size: 11, weight: .medium)).foregroundStyle(etat.couleur)
        }
        .padding(.horizontal, 9).padding(.vertical, 3)
        .background(Capsule().fill(etat.couleur.opacity(0.14)))
    }
}

struct Bouton: View {
    let symbole: String
    let action: () -> Void
    @State private var survol = false
    var body: some View {
        Image(systemName: symbole).font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.sable.opacity(survol ? 0.95 : 0.45))
            .frame(width: 24, height: 24)
            .background(Circle().fill(Color.sable.opacity(survol ? 0.12 : 0)))
            .contentShape(Circle())
            .onHover { survol = $0 }
            .onTapGesture(perform: action)
    }
}

/// Le terminal (une vue AppKit) posé dans la case. Le conteneur permet de déplacer la session d'une case à l'autre.
struct TerminalHote: NSViewRepresentable {
    let vue: NSView
    func makeNSView(context: Context) -> NSView { let c = NSView(); poser(c); return c }
    func updateNSView(_ c: NSView, context: Context) { poser(c) }
    private func poser(_ c: NSView) {
        guard vue.superview !== c else { return }
        vue.removeFromSuperview()
        vue.frame = c.bounds
        vue.autoresizingMask = [.width, .height]
        c.addSubview(vue)
    }
}

/// le titre perso d'une case : clic pour l'écrire (ou ⌘R), ↩ garde, esc annule
struct TitreCase: View {
    @ObservedObject var g: Grille
    @ObservedObject var s: Session
    let i: Int
    @FocusState private var focus: Bool
    @State private var survol = false

    var body: some View {
        Group {
            if g.titreEdite == i {
                TextField("Ce que fait ce terminal", text: $g.texteTitre)
                    .textFieldStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.sable)
                    .multilineTextAlignment(.center)
                    .focused($focus)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Capsule().fill(Color.ombre.opacity(0.9)))
                    .overlay(Capsule().strokeBorder(Color.ocre.opacity(0.7), lineWidth: 1))
                    .frame(maxWidth: 320)
                    .onAppear { DispatchQueue.main.async { focus = true } }
            } else if !s.note.isEmpty {
                Text(s.note).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.ocre)
                    .lineLimit(1).truncationMode(.tail)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Capsule().fill(Color.ocre.opacity(survol ? 0.18 : 0.10)))
                    .contentShape(Capsule())
                    .onHover { survol = $0 }
                    .onTapGesture { g.editerTitre(i) }
                    .help("Clic ou ⌘R pour changer le titre")
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "pencil").font(.system(size: 10, weight: .semibold))
                    Text("titre").font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Color.sable.opacity(survol ? 0.7 : 0.22))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.sable.opacity(survol ? 0.10 : 0)))
                .contentShape(Capsule())
                .onHover { survol = $0 }
                .onTapGesture { g.editerTitre(i) }
                .help("Ajouter un titre (⌘R)")
            }
        }
        .animation(.easeOut(duration: 0.12), value: survol)
    }
}

// MARK: - Une case vide

struct VueVide: View {
    let i: Int
    let actif: Bool
    let action: () -> Void
    @State private var survol = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: rayon).fill(Color.ombre.opacity(survol ? 0.35 : 0.45))
                .glassEffect(.regular, in: .rect(cornerRadius: rayon))
            RoundedRectangle(cornerRadius: rayon)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [8, 7]))
                .foregroundStyle(actif ? Color.ocre.opacity(0.7) : Color.sable.opacity(survol ? 0.6 : 0.25))
                .padding(1)
            VStack(spacing: 14) {
                ZStack {
                    Circle().fill(survol ? Color.terre : Color.sable.opacity(0.1)).frame(width: 64, height: 64)
                    Image(systemName: "plus").font(.system(size: 28, weight: .light)).foregroundStyle(Color.sable)
                }
                Text("Ouvrir un projet").font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.sable.opacity(survol ? 0.95 : 0.6))
                Text("⌘\(i + 1)").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ocre.opacity(0.6))
            }
            VStack { HStack { Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ocre.opacity(0.8)); Spacer() }; Spacer() }
                .padding(16)
        }
        .contentShape(Rectangle())
        .onHover { survol = $0 }
        .onTapGesture(perform: action)
        .animation(.easeOut(duration: 0.15), value: survol)
    }
}

// MARK: - Le choix du projet, dans la case

struct VueChoix: View {
    @ObservedObject var g: Grille
    let i: Int
    @FocusState private var focus: Bool
    @State private var survolee: Int?

    var body: some View {
        let liste = g.filtres
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "folder").font(.system(size: 18, weight: .light)).foregroundStyle(Color.ocre)
                TextField("Ouvrir un projet", text: $g.recherche)
                    .textFieldStyle(.plain).font(.system(size: 19, weight: .light)).foregroundStyle(Color.sable)
                    .focused($focus)
                Text("\(i + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ocre.opacity(0.8))
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            Rectangle().fill(Color.sable.opacity(0.12)).frame(height: 1)
            ScrollViewReader { defile in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(liste.enumerated()), id: \.element.id) { k, p in
                            HStack(spacing: 12) {
                                Rectangle().fill(k == g.selection ? Color.sable : Color.ocre.opacity(0.6))
                                    .frame(width: 6, height: 6).rotationEffect(.degrees(45))
                                Text(p.nom).font(.system(size: 14, weight: .medium)).foregroundStyle(Color.sable).lineLimit(1)
                                Spacer()
                                Text(p.detail).font(.system(size: 10.5)).foregroundStyle(Color.sable.opacity(0.4))
                                    .lineLimit(1).truncationMode(.head)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9).fill(k == g.selection ? Color.terre.opacity(0.85)
                                                                               : (survolee == k ? Color.sable.opacity(0.10) : .clear)))
                            .contentShape(Rectangle())
                            .onHover { dessus in survolee = dessus ? k : (survolee == k ? nil : survolee) }
                            .id(k)
                            .onTapGesture { g.selection = k; g.validerChoix(modeDepuis(NSEvent.modifierFlags)) }
                        }
                        if liste.isEmpty {
                            Text("Aucun dossier. Ajoute-le dans ~/.grille/projets.txt")
                                .font(.system(size: 12)).foregroundStyle(Color.sable.opacity(0.5)).padding(.top, 24)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: g.selection) { _, s in defile.scrollTo(s) }
            }
            Rectangle().fill(Color.sable.opacity(0.12)).frame(height: 1)
            HStack(spacing: 14) {
                Touche("↩", "Claude"); Touche("⌘↩", "reprendre"); Touche("⇧↩", "terminal"); Spacer(); Touche("esc", "fermer")
            }
            .padding(.horizontal, 18).padding(.vertical, 9)
        }
        .background {
            RoundedRectangle(cornerRadius: rayon).fill(Color.ombre.opacity(0.82))
                .glassEffect(.regular, in: .rect(cornerRadius: rayon))
        }
        .clipShape(RoundedRectangle(cornerRadius: rayon))
        .overlay(RoundedRectangle(cornerRadius: rayon).strokeBorder(Color.ocre.opacity(0.7), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.45), radius: 18)
        .onAppear { focus = true }
    }
}

struct Touche: View {
    let touche: String, texte: String
    init(_ t: String, _ x: String) { touche = t; texte = x }
    var body: some View {
        HStack(spacing: 5) {
            Text(touche).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ocre)
            Text(texte).font(.system(size: 11)).foregroundStyle(Color.sable.opacity(0.55))
        }
    }
}

// MARK: - La barre du bas : les raccourcis, et l'état de chaque case

struct Barre: View {
    @ObservedObject var g: Grille
    var body: some View {
        HStack(spacing: 16) {
            Legende("GTM", couleur: .ocre)
            HStack(spacing: 5) {
                ForEach(0..<g.nbCases, id: \.self) { i in
                    let e = g.cases[i]?.etat
                    Circle()
                        .fill(g.cases[i] == nil ? Color.clear : (e?.couleur ?? Color.sable.opacity(0.5)))
                        .overlay(Circle().strokeBorder(Color.sable.opacity(g.cases[i] == nil ? 0.3 : 0), lineWidth: 1))
                        .frame(width: 8, height: 8)
                        .overlay(Circle().strokeBorder(Color.sable, lineWidth: g.focus == i ? 1.5 : 0).padding(-3))
                        .onTapGesture { g.aller(i) }
                }
            }
            if let a = g.alerteHooks {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11))
                    Text(a).font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Color(red: 0.96, green: 0.36, blue: 0.30))
            }
            Spacer()
            Touche("⌘F", "chercher"); Touche("⌘+ ⌘)", "taille");
            Touche("⌘1…6", "aller"); Touche("⌘↩", "agrandir"); Touche("⌘T", "nouveau"); Touche("⌘R", "titre")
            Touche("⌘0", "celle qui t'attend"); Touche("⌘⌥ flèches", "bouger"); Touche("glisser l'en-tête", "déplacer"); Touche("⌃⌘ flèches", "échanger"); Touche("⌘W", "fermer")
        }
        .padding(.horizontal, 6)
    }
}

// MARK: - Le contexte d'une conv, dans l'en-tête de sa case

/// vert tant qu'il y a de la place, ocre à partir de 50 %, rouge à partir de 80 % (bientôt la compaction)
func couleurRemplissage(_ p: Int) -> Color {
    p >= 80 ? Color(red: 0.96, green: 0.36, blue: 0.30) : (p >= 50 ? .ocre : Color(red: 0.56, green: 0.82, blue: 0.47))
}

struct JaugeContexte: View {
    let c: Contexte
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "text.bubble").font(.system(size: 10, weight: .semibold))
            Jauge(pourcent: c.pourcent, largeur: 38)
            Text("\(c.pourcent) %").font(.system(size: 11, weight: .medium)).monospacedDigit()
        }
        .foregroundStyle(couleurRemplissage(c.pourcent))
        .help("Contexte de la conv : \(jetonsCourts(c.jetons)) sur \(jetonsCourts(c.taille))")
    }
}

struct Jauge: View {
    let pourcent: Int
    var largeur: CGFloat = 60
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.sable.opacity(0.14))
            Capsule().fill(couleurRemplissage(pourcent))
                .frame(width: max(3, largeur * CGFloat(min(max(pourcent, 0), 100)) / 100))
        }
        .frame(width: largeur, height: 5)
    }
}

// MARK: - Le bandeau du haut : les crédits du compte, et le nombre de cases

struct Bandeau: View {
    @ObservedObject var g: Grille
    var body: some View {
        HStack(spacing: 22) {
            Legende("Crédits", couleur: .ocre)
            if let c = g.credits {
                if let l = c.session { BlocLimite(nom: "Session 5 h", l: l) }
                if let l = c.semaine { BlocLimite(nom: "Semaine", l: l) }
            } else {
                Text("en attente d'une réponse de Claude").font(.system(size: 11)).foregroundStyle(Color.sable.opacity(0.45))
            }
            let ctx = g.cases.prefix(g.nbCases).compactMap { $0?.contexte?.pourcent }
            if let m = ctx.max(), m >= 80 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11))
                    Text("une conv est à \(m) % de contexte").font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(couleurRemplissage(m))
            }
            Spacer()
            HStack(spacing: 8) {
                Text("Cases").font(.system(size: 11)).foregroundStyle(Color.sable.opacity(0.5))
                ForEach(taillesPossibles, id: \.self) { t in
                    let possible = t >= g.minimumTaille
                    Text("\(t)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(g.taille == t ? Color.ombre : Color.sable.opacity(possible ? 0.75 : 0.25))
                        .frame(width: 24, height: 20)
                        .background(Capsule().fill(g.taille == t ? Color.ocre : Color.sable.opacity(possible ? 0.08 : 0)))
                        .contentShape(Capsule())
                        .onTapGesture { g.changerTaille(cases: t) }
                        .help(possible ? "Passer à \(t) cases" : "Ferme d'abord les cases en trop")
                }
            }
        }
        .padding(.horizontal, 6)
    }
}

struct BlocLimite: View {
    let nom: String
    let l: Limite
    var body: some View {
        HStack(spacing: 8) {
            Text(nom).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.sable.opacity(0.7))
            Jauge(pourcent: l.pourcent, largeur: 90)
            Text("\(l.pourcent) %").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(couleurRemplissage(l.pourcent))
            if let r = l.reset {
                Text("· repart \(heureReset(r))").font(.system(size: 11)).foregroundStyle(Color.sable.opacity(0.45))
            }
        }
    }
}

// MARK: - Au lancement : combien de cases ?

struct ChoixTaille: View {
    @ObservedObject var g: Grille
    @State private var survol: Int?
    var body: some View {
        ZStack {
            Color.ombre.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 26) {
                Text("Combien de cases ?").font(.system(size: 26, weight: .light)).foregroundStyle(Color.sable)
                HStack(spacing: 22) {
                    ForEach(taillesPossibles, id: \.self) { t in
                        let possible = t >= g.minimumTaille
                        let choisi = g.taille == t
                        VStack(spacing: 14) {
                            Miniature(t: t, actif: choisi || survol == t)
                            Text("\(t)").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.sable)
                            Text("touche \(t)").font(.system(size: 10.5)).foregroundStyle(Color.ocre.opacity(0.7))
                        }
                        .padding(22)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.ombre.opacity(0.85))
                            .glassEffect(.regular, in: .rect(cornerRadius: 16)))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(choisi ? Color.ocre : Color.sable.opacity(survol == t ? 0.4 : 0.12),
                                                                                lineWidth: choisi ? 2 : 1))
                        .opacity(possible ? 1 : 0.35)
                        .contentShape(Rectangle())
                        .onHover { survol = $0 ? t : (survol == t ? nil : survol) }
                        .onTapGesture { g.validerTaille(t) }
                    }
                }
                Text(g.minimumTaille > 3 ? "\(g.cases.compactMap { $0 }.count) sessions tournent déjà · tu pourras en ajouter en route (bandeau du haut ou ⌘T)"
                                          : "↩ garde le dernier choix · tu pourras en ajouter en route (bandeau du haut ou ⌘T)")
                    .font(.system(size: 12)).foregroundStyle(Color.sable.opacity(0.5))
            }
        }
    }
}

/// le dessin de la grille : 3 en ligne, 4 en carré, 6 en 3×2
struct Miniature: View {
    let t: Int
    let actif: Bool
    var body: some View {
        let col = t == 4 ? 2 : 3, lig = t == 3 ? 1 : 2
        VStack(spacing: 5) {
            ForEach(0..<lig, id: \.self) { _ in
                HStack(spacing: 5) {
                    ForEach(0..<col, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4).fill(actif ? Color.ocre.opacity(0.85) : Color.sable.opacity(0.25))
                    }
                }
            }
        }
        .frame(width: 120, height: 78)
    }
}
