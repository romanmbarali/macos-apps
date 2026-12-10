# macOS apps

Ten small native macOS apps I built for my own Mac, in Swift and SwiftUI, with no Xcode project. Nine of them are a single `main.swift` compiled with `swiftc` by a short `build.sh`, with no dependencies. GTM grew bigger: it is a small Swift package with real terminals inside ([SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)) and an embedded tmux. They all share one design file (`Canyon/Canyon.swift`): terracotta, ochre and sand, like a sandstone canyon.

Built with Claude Code as a pair programmer: I design the app and decide how it should feel, then we write and iterate on it together.

| | App | What it does |
|---|---|---|
| <img src="docs/icons/Glisse.png" width="56"> | **[Glisse](Glisse)** | Hold Shift while dragging a file and a conversion wheel appears: images, PDF, documents, video and audio converted in one gesture. |
| <img src="docs/icons/Craie.png" width="56"> | **[Craie](Craie)** | Draw on top of any screen with ⌥⇧D: pen, arrows, shapes, text, images, eraser, undo and redo. One transparent layer per display. |
| <img src="docs/icons/Jauge.png" width="56"> | **[Jauge](Jauge)** | The state of the Mac in one word, from the menu bar. Memory pressure and swap first, then CPU and heat, grouped by app, with a button to quit the culprit. |
| <img src="docs/icons/BilanMails.png" width="56"> | **[Bilan Mails](BilanMails)** | Reads every mailbox in Apple Mail through AppleScript, then asks Claude Code (`claude -p`) to sort what actually matters: to-dos, meetings, money, scams. |
| <img src="docs/icons/Etagere.png" width="56"> | **[Étagère](Etagere)** | A shelf in the menu bar: drop files, images or text on it, drag them back out later into any app. Handles promised files from Photos and Mail. |
| <img src="docs/icons/Compresseur.png" width="56"> | **[Compresseur](Compresseur)** | Drop images or PDFs and get a lighter copy next to the original. HEIC to JPEG, transparent PNGs kept, PDFs recompressed with selectable text. |
| <img src="docs/icons/Flow.png" width="56"> | **[Flow](Flow)** | One click to enter focus mode: desktop hidden under an animated canyon dusk, Dock and menu bar hidden, focus music generated live with AVAudioEngine. |
| <img src="docs/icons/Eveille.png" width="56"> | **[Éveillé](Eveille)** | Keeps the Mac awake, including lid closed, with five safety nets (timer, low battery, crash recovery, a launchd guard). |
| <img src="docs/icons/Grille.png" width="56"> | **[GTM](Grille)** | Grille: Terminal Management. One full-screen window split into 3, 4 or 6 real terminals, each running Claude Code. Colored dots show which one is working, done or waiting for me, with a notification, the context gauge of each conversation and my Claude credits at the top. Sessions live in tmux, so quitting the app never stops a Claude. |
| <img src="docs/icons/NettoyageClavier.png" width="56"> | **[Nettoyage Clavier](NettoyageClavier)** | Locks the keyboard (keys, modifiers and media keys) while you clean it, with a countdown and several ways to never get stuck. |

## Build

Requirements: macOS 26 and Xcode (only for `actool`, which compiles the Liquid Glass icon).

```sh
cd Glisse
./build.sh   # compiles, signs ad hoc and installs into ~/Applications
```

Nettoyage Clavier asks for Accessibility permission the first time. After a rebuild, macOS may ask again.

GTM builds with `swift build` (Swift package) and needs a `tmux` binary in `Grille/vendor/`. `paquet.sh` makes a zip with an installer that adds GTM's two Claude Code hooks to `~/.claude/settings.json` without touching the rest (instructions in French in `Grille/distribution/LISEZMOI.md`).

## Notes

- The code and comments are in French, the language I think in.
- Every app but GTM is one file, on purpose: easy to read top to bottom, easy to change.

## License

MIT
