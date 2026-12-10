import AppKit
import Carbon
import SwiftUI
import UserNotifications

// GTM (Grille : Terminal Management), ex-Grille 3
// Une seule app en plein écran : 6 cases de verre (3×2) sur le canyon, avec de vrais terminaux dedans.
// Clic sur une case (ou ⌘1…6) → choix du projet → Claude s'ouvre dans la case.
// ⌘↩ agrandit la case · ⌘0 va à celle qui t'attend · ⌘⌥ flèches bouge · ⌃⌘ flèches échange · ⌘W ferme (×2 si Claude bosse)
// ⌃⇧G (partout) : faire venir Grille 3
// Les états de Claude viennent des mêmes hooks que Grille v2 (~/.grille/etats).

final class FenetreGrille: NSWindow {
    override var canBecomeKey: Bool { true }
}

// MARK: - Raccourci global (Carbon)

var actionGlobale: () -> Void = {}

func installerRaccourciGlobal() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
        DispatchQueue.main.async { actionGlobale() }
        return noErr
    }, 1, &spec, nil, nil)
    var ref: EventHotKeyRef?
    RegisterEventHotKey(UInt32(kVK_ANSI_G), UInt32(controlKey | shiftKey), EventHotKeyID(signature: OSType(0x4752_3333), id: 1),
                        GetApplicationEventTarget(), 0, &ref)
}

// MARK: - App

@MainActor
final class App: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let g = Grille()
    var fenetre: FenetreGrille!
    var veille: Veille?
    var veilleInfos: Veille?

    func applicationDidFinishLaunching(_ n: Notification) {
        try? FileManager.default.createDirectory(at: dossierEtats, withIntermediateDirectories: true)
        Tmux.ecrireConf()
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        installerMenu()

        let ecran = NSScreen.main ?? NSScreen.screens[0]
        fenetre = FenetreGrille(contentRect: ecran.visibleFrame,
                                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                backing: .buffered, defer: false)
        fenetre.titlebarAppearsTransparent = true
        fenetre.titleVisibility = .hidden
        fenetre.title = "GTM"
        fenetre.backgroundColor = Canyon.ombre
        fenetre.collectionBehavior = [.fullScreenPrimary]
        fenetre.isReleasedWhenClosed = false
        fenetre.contentView = NSHostingView(rootView: VueGrille(g: g))
        g.fenetre = fenetre
        fenetre.makeKeyAndOrderFront(nil)
        NSApp.activate()
        fenetre.toggleFullScreen(nil)

        installerClavier()
        actionGlobale = { [weak self] in self?.montrer() }
        installerRaccourciGlobal()
        // les sessions tmux qui tournaient encore reviennent dans leurs cases
        g.restaurer()
        g.verifierHooks()
        g.rafraichir()
        // les pastilles : relues dès qu'un hook écrit (FSEvents), plus un tour toutes les 10 s par sécurité
        veille = Veille(dossierEtats) { [weak self] in MainActor.assumeIsolated { self?.g.rafraichir() } }
        // le contexte et les crédits : réécrits par la barre d'état de Claude à chaque réponse
        try? FileManager.default.createDirectory(at: dossierInfos, withIntermediateDirectories: true)
        g.rafraichirInfos()
        veilleInfos = Veille(dossierInfos) { [weak self] in MainActor.assumeIsolated { self?.g.rafraichirInfos() } }
        var tours = 0
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.g.rafraichir()
                self?.g.rafraichirInfos()
                tours += 1
                if tours % 6 == 0 { self?.g.verifierHooks() }
            }
        }
        // l'écran « combien de cases ? » s'affiche d'abord ; le clavier va à la grille une fois le choix fait
    }

    func montrer() {
        if NSApp.isActive && fenetre.isKeyWindow { NSApp.hide(nil); return }
        NSApp.activate()
        fenetre.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        fenetre.makeKeyAndOrderFront(nil)
        return false
    }

    /// ⌘Q : Grille se ferme mais les sessions continuent dans tmux ; elles reviennent au prochain lancement
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        g.detacherTout()
        return .terminateNow
    }

    /// ⌥⌘Q : tout arrêter pour de bon
    @objc func toutFermerEtQuitter() {
        let n = g.cases.compactMap { $0 }.count
        if n > 0 {
            let a = NSAlert()
            a.messageText = n == 1 ? "Arrêter la session en cours ?" : "Arrêter les \(n) sessions en cours ?"
            a.informativeText = "Claude s'arrêtera dans chaque case. (⌘Q, lui, ferme GTM sans rien arrêter.)"
            a.addButton(withTitle: "Tout arrêter")
            a.addButton(withTitle: "Annuler")
            guard a.runModal() == .alertFirstButtonReturn else { return }
            g.fermerTout()
        }
        NSApp.terminate(nil)
    }

    @objc func plusGrand() { g.changerTaille(1) }
    @objc func plusPetit() { g.changerTaille(-1) }
    @objc func chercher() { g.ouvrirRecherche() }

    // MARK: Clavier

    func installerClavier() {
        NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] ev in
            guard let self else { return ev }
            let g = self.g
            // clic dans la liste des projets : on ne touche à rien, sinon la liste se fermait avant le clic
            if let c = g.choix, g.cadres.indices.contains(c), let h = ev.window?.contentView?.bounds.height {
                let p = CGPoint(x: ev.locationInWindow.x, y: h - ev.locationInWindow.y)
                if g.cadres[c].contains(p) { return ev }
            }
            DispatchQueue.main.async { g.suivreFocus() }
            return ev
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            guard let self else { return ev }
            let g = self.g
            let f = ev.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // l'écran de départ « combien de cases ? » : 3, 4, 6 (touches du haut ou pavé), ↩ garde le dernier choix
            if g.choixTaille {
                let touches: [UInt16: Int] = [20: 3, 21: 4, 22: 6, 85: 3, 86: 4, 88: 6]
                if let t = touches[ev.keyCode] { g.validerTaille(t) }
                else if [36, 76, 53].contains(ev.keyCode) { g.validerTaille(taillesPossibles.first { $0 >= max(g.taille, g.minimumTaille) } ?? nbMax) }
                return nil
            }

            // le choix du projet est ouvert : flèches, ↩, esc
            if g.choix != nil {
                switch ev.keyCode {
                case 53: g.choix = nil; if let s = g.cases[g.focus] { self.fenetre.makeFirstResponder(s.vue) }; return nil
                case 125: g.bouger(1); return nil
                case 126: g.bouger(-1); return nil
                case 36, 76: g.validerChoix(modeDepuis(f)); return nil
                default: break
                }
            }

            // le titre perso est en cours d'écriture : ↩ garde, esc annule
            if g.titreEdite != nil {
                switch ev.keyCode {
                case 53: g.annulerTitre(); return nil
                case 36, 76: g.validerTitre(); return nil
                default: break
                }
            }

            // la recherche est ouverte : ↩ cherche (puis le suivant), esc ferme
            if g.cherche != nil {
                switch ev.keyCode {
                case 53: g.fermerRecherche(); return nil
                case 36, 76: g.validerRecherche(); return nil
                default: break
                }
            }

            guard f.contains(.command) else { return ev }
            let lettre = ev.charactersIgnoringModifiers?.lowercased() ?? ""
            let chiffres: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5]   // touches 1…6, quelle que soit la disposition
            let fleches: [UInt16: Grille.Sens] = [123: .gauche, 124: .droite, 126: .haut, 125: .bas]

            if let i = chiffres[ev.keyCode], f == .command { g.aller(i); return nil }
            if ev.keyCode == 29, f == .command { g.allerALAttente(); return nil }          // ⌘0
            if ev.keyCode == 36 || ev.keyCode == 76, f == .command { g.basculerZoom(); return nil }
            if let s = fleches[ev.keyCode] {
                if f.contains(.option) { g.deplacerFocus(s); return nil }
                if f.contains(.control) { g.echanger(s); return nil }
            }
            // ⌘+ / ⌘− (la touche = ou + et la touche à sa gauche, ) sur un clavier français, - sur un anglais)
            if f.subtracting(.shift) == .command, [24, 69].contains(ev.keyCode) { g.changerTaille(1); return nil }
            if f.subtracting(.shift) == .command, [27, 78].contains(ev.keyCode) { g.changerTaille(-1); return nil }
            if f == .command && lettre == "f" { g.ouvrirRecherche(); return nil }
            if f == .command && lettre == "g" { g.validerRecherche(); return nil }
            if f == .command && lettre == "t" { g.nouvelle(); return nil }
            if f == .command && lettre == "r" { g.editerTitre(g.focus); return nil }
            if f == .command && lettre == "w" { g.demanderFermeture(g.focus); return nil }
            return ev
        }
    }

    // MARK: Menu (pour ⌘C / ⌘V / ⌘Q, et pour retrouver les raccourcis)

    func installerMenu() {
        let barre = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "Modifier la liste des projets…", action: #selector(ouvrirListe), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Masquer GTM", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quitter GTM (les sessions continuent)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        app.addItem(withTitle: "Tout arrêter et quitter", action: #selector(toutFermerEtQuitter), keyEquivalent: "q")
            .keyEquivalentModifierMask = [.option, .command]
        let edition = NSMenu(title: "Édition")
        edition.addItem(withTitle: "Copier", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edition.addItem(withTitle: "Coller", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edition.addItem(withTitle: "Tout sélectionner", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edition.addItem(.separator())
        edition.addItem(withTitle: "Chercher…", action: #selector(chercher), keyEquivalent: "f")
        let presentation = NSMenu(title: "Présentation")
        presentation.addItem(withTitle: "Texte plus grand", action: #selector(plusGrand), keyEquivalent: "+")
        presentation.addItem(withTitle: "Texte plus petit", action: #selector(plusPetit), keyEquivalent: "-")
        presentation.addItem(withTitle: "Plein écran", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
            .keyEquivalentModifierMask = [.control, .command]
        for (titre, sous) in [("GTM", app), ("Édition", edition), ("Présentation", presentation)] {
            let item = NSMenuItem(title: titre, action: nil, keyEquivalent: "")
            item.submenu = sous
            barre.addItem(item)
        }
        NSApp.mainMenu = barre
    }

    @objc func ouvrirListe() { NSWorkspace.shared.open(fichierProjets) }

    // MARK: Notifications

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                            withCompletionHandler fini: @escaping (UNNotificationPresentationOptions) -> Void) {
        fini([.banner, .list])
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                            withCompletionHandler fini: @escaping () -> Void) {
        let i = r.notification.request.content.userInfo["case"] as? Int
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApp.activate()
                self.fenetre.makeKeyAndOrderFront(nil)
                if let i { self.g.aller(i) }
            }
        }
        fini()
    }
}

let app = NSApplication.shared
let delegue = MainActor.assumeIsolated { App() }
app.delegate = delegue
app.setActivationPolicy(.regular)
app.run()
