import CoreServices
import Foundation

// Surveille un dossier avec FSEvents : l'action part dès qu'un fichier y est écrit, créé ou supprimé.
// Sert pour ~/.grille/etats (les hooks Claude) : les pastilles changent tout de suite, sans relire le disque chaque seconde.

final class Veille {
    private var flux: FSEventStreamRef?
    private let action: () -> Void

    init(_ dossier: URL, action: @escaping () -> Void) {
        self.action = action
        var contexte = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                            retain: nil, release: nil, copyDescription: nil)
        let rappel: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<Veille>.fromOpaque(info).takeUnretainedValue().action()
        }
        let drapeaux = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        guard let f = FSEventStreamCreate(nil, rappel, &contexte, [dossier.path] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.05, drapeaux) else { return }
        FSEventStreamSetDispatchQueue(f, .main)
        FSEventStreamStart(f)
        flux = f
    }

    deinit {
        guard let f = flux else { return }
        FSEventStreamStop(f)
        FSEventStreamInvalidate(f)
        FSEventStreamRelease(f)
    }
}
