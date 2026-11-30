# Leonuesen X2

**English** · [Deutsch](#deutsch)

Leonuesen X2 runs an Xbox Series title on Linux under Proton with a **direct Vulkan renderer**. It is a fork of
[VKtory](https://github.com/vktory6/VKtory), which is a fork of [VIctory](https://github.com/Marvisak/VIctory)
(see [CREDITS.md](CREDITS.md)). It adds an AppImage with a launcher and in-app updates, and adapts the renderer to
smaller cards: it is developed for an AMD RX 6600-class card (RDNA2, 8 GB) on SteamOS.

This is a port of the title's platform layer, not an emulator. The title's own x64 code runs natively; the project
supplies a loader, the console's system libraries, and a renderer that runs the title's GPU work on a PC card.

**Nothing from the title is included.** You need your own, legally obtained copy of the title. The repository holds
no game files, shaders, captures, saves or data tables ([docs/asset-policy.md](docs/asset-policy.md)).

## Expectations

**This is a work in progress. It is not ready to play like a finished port.**

- **Not 30 fps yet**, not even on the upstream reference card (RX 9070 XT: about 17-23 fps depending on the
  scene). Smaller cards are slower; how much is what the test builds of this fork measure.
- **Not at console parity.** Lighting and effects still differ in places, and there are known visual bugs (the
  upstream list: [docs/ROADMAP.md](docs/ROADMAP.md)).
- **The first start is slow.** Shaders are translated while you play (an overlay shows the progress) and kept;
  later starts translate only what is new.
- **Expect crashes and black screens.** Report them with the log (below).

## How it works

| Part | Where | What it does |
|---|---|---|
| Loader | `crates/victory-loader`, `crates/victory-pe` | Maps the title's executable and DLLs, resolves imports |
| HLE | `crates/victory-hle` | The console system libraries (memory, files, DirectStorage, input, audio, saves, timers, ...) |
| umem | `greenfield/umem`, `greenfield/wine/umem-*` | Title memory *is* GPU memory, at the console's addresses: no copies of title memory each frame |
| vkback | `greenfield/vkback`, `greenfield/wine/vkback-unix` | The renderer: records the title's command lists straight into Vulkan, on the Linux side of Wine |
| Shader translator | `crates/victory-shader` | Console shader code to DXIL; [dxil-spirv](https://github.com/HansKristian-Work/dxil-spirv) then makes SPIR-V |
| Launcher | `packaging/appimage` | The AppImage: Proton, game folder, logs, shader warm-up, updates |

## Requirements

- Linux on x86-64 with an AMD card on the RADV driver (Mesa). The renderer needs a recent Mesa: it uses
  descriptor buffers, mesh shaders, sparse buffers and dma-buf memory (the launcher checks the driver and logs what
  is missing). RDNA2 or newer.
- Steam with **Proton Experimental** (Library, Tools). Other Proton versions can be chosen; Experimental is the one
  the renderer is built and tested with.
- `python3` (Proton needs it). Optional: `vulkan-tools` (driver details in the log), MangoHud (overlay).
- Your own copy of the title (its folder with the executable).
- Enough memory: on the reference system the title's memory is about 11 GB, about 3 GB of it on the card. The
  launcher logs RAM, swap, VRAM and the card's GTT size.

## Using the AppImage

1. Download `Leonuesen-X2-x86_64.AppImage` from the [releases](../../releases), make it executable, start it.
2. The first start takes over the game folder and saves of Leonuesen Dark (the D3D12 line), if it is installed,
   as a copy; otherwise it asks for the game folder. With more than one Proton it asks which one to use.
3. The start window shows the game folder, Proton, the settings and a newer release if there is one (download,
   SHA-256 check, restart; settings, saves, shaders and logs stay). **F1** in the game's window opens the same
   settings while the game runs; "Neu starten" starts the game again with them.
4. **Resizable BAR** should be on (BIOS: "Above 4G Decoding" and "Re-Size BAR Support", CSM off). The renderer puts
   the title memory the card reads all the time into VRAM only when the CPU can see all of it; without it everything
   stays in system RAM and the card fetches it over PCIe. The launcher says which it is.

| Setting (start window, F1) | Choices |
|---|---|
| Console | **Series S** (default: less work for the card, less memory) or Series X (the full picture) |
| Picture size for the title | **1080p** (default) or 4K |
| Title graphics | **Minimal** (default: fewer distant objects and grass), Low, as the title has them |
| Window | **Window** of at most 1600x900, or fullscreen |
| Performance overlay | MangoHud **on** (default) or off |

Logs: `~/.local/share/leonuesen-x2/logs` (also linked next to the AppImage as `Leonuesen-X2-master.log` and
`Leonuesen-X2-logs/`). Each start writes a master log and a run folder with the renderer's `vk.log`; the end of the
master log sums up the frame rate. **F9** in the game window marks a moment (a line in `vk.log` and a screenshot in
the run folder). `--report` packs logs and the last run folder into one archive for a bug report.

| Command | Effect |
|---|---|
| (none) | Update check, then the game |
| `--setup` | Choose the game folder and Proton again |
| `--run` | The game without the start window and the update check |
| `--update`, `--report`, `--log`, `--version` | Update only, report archive, show the last log, version |

| Environment | Effect |
|---|---|
| `LEONUESEN_CONSOLE=series-s\|series-x` | The console the title runs as (default Series S) |
| `LEONUESEN_DISPLAY=4k` | The title is told a 3840x2160 display (default 1920x1080) |
| `LEONUESEN_FULLSCREEN=1` | The window as large as the screen (default at most 1600x900) |
| `LEONUESEN_GRAPHICS=maximal\|performance\|game` | The title's own graphics settings (default `maximal`: fewer distant objects, no motion blur) |
| `LEONUESEN_HUD=0` | No MangoHud overlay |
| `LEONUESEN_WARM=0` | No shader warm step before the start |
| `LEONUESEN_LAT=1` | The renderer's latency trace in the run folder (`greenfield/tools/frec/frames.py`) |
| `VICTORY_OWN_UPSCALER=0` | The title chooses its upscaler itself (default: its own, also on a Series S; the console's FidelityFX upscaler does not run here) |
| `LEONUESEN_PROTON=<folder>`, `LEONUESEN_NO_UPDATE=1`, `LEONUESEN_DEBUG=1` | Proton folder, no update check, debug log level |

Settings set in the environment win over the start window's at a start. The AppImage carries the BCPack format's
constant tables as VIctory ships them (VIctory's `docs/asset-policy.md`, "The one exception"); this repository does
not.

## Building

The workflow `.github/workflows/appimage.yml` builds everything and packs the AppImage; a push to
`release/vX.Y.Z-test.N` publishes it as a release. Locally, the upstream scripts still work:

```sh
cp tools/vktory.example.conf vktory.conf   # then set your paths (git-ignored)
tools/build-dxil-probe.sh                  # once: dxil-spirv + dxil-probe
tools/build.sh                             # victory.exe, libvkback_unix.so, translate-dir, rect-gs, vk-store
packaging/appimage/test_launcher.sh        # the launcher's tests
```

Tests that need no card: `cargo test -p victory-shader -p victory-formats -p victory-core -p xtask` and
`(cd greenfield && cargo test -p frame -p vkback --lib)`. The codebase rules are upstream's:
[docs/AGENTS.md](docs/AGENTS.md). The state of this fork, its measurements and plan: [docs/HANDOVER.md](docs/HANDOVER.md).

## Contributing

Issues and pull requests are welcome. Keep the game out of them: no screenshots, videos, game files, shader dumps
or captures, and no story, characters or places. Describe problems technically (the scene, what renders wrong,
frame times, logs with our own messages). Changes that help every card belong upstream in VKtory, one topic per
pull request.

## License

GPL-3.0-or-later, as VIctory and VKtory. See [LICENSE](LICENSE); contributors are listed in [CREDITS.md](CREDITS.md).

---

<a id="deutsch"></a>

# Leonuesen X2 (Deutsch)

[English](#leonuesen-x2) · **Deutsch**

Leonuesen X2 startet einen Xbox-Series-Titel unter Linux mit Proton und einem **direkten Vulkan-Renderer**. Es ist
ein Fork von [VKtory](https://github.com/vktory6/VKtory), das selbst ein Fork von
[VIctory](https://github.com/Marvisak/VIctory) ist (siehe [CREDITS.md](CREDITS.md)). Dazu kommen eine AppImage mit
Launcher und Updates im Programm sowie Anpassungen an kleinere Grafikkarten: Entwickelt wird für eine Karte der Klasse
AMD RX 6600 (RDNA2, 8 GB) unter SteamOS.

Das ist eine Portierung der Plattformschicht des Titels, kein Emulator. Der x64-Code des Titels läuft direkt; das
Projekt liefert einen Loader, die Systembibliotheken der Konsole und einen Renderer, der die Grafikarbeit des Titels
auf einer PC-Karte ausführt.

**Nichts vom Titel ist enthalten.** Du brauchst deine eigene, legal erworbene Kopie. Das Repository enthält keine
Spieldateien, Shader, Mitschnitte, Spielstände oder Datentabellen ([docs/asset-policy.md](docs/asset-policy.md)).

## Erwartungen

**Das Projekt ist in Arbeit. Es spielt sich noch nicht wie eine fertige Portierung.**

- **Noch keine 30 fps**, auch nicht auf der Referenzkarte von VKtory (RX 9070 XT: je nach Szene etwa 17-23 fps).
  Kleinere Karten sind langsamer; wie viel, messen die Test-Builds dieses Forks.
- **Noch nicht wie auf der Konsole.** Licht und Effekte weichen stellenweise ab, und es gibt bekannte Bildfehler
  (die Liste von VKtory: [docs/ROADMAP.md](docs/ROADMAP.md)).
- **Der erste Start ist langsam.** Shader werden beim Spielen übersetzt (eine Anzeige zeigt den Fortschritt) und
  aufbewahrt; spätere Starts übersetzen nur Neues.
- **Abstürze und schwarze Bilder kommen vor.** Bitte mit Log melden (unten).

## Wie es funktioniert

| Teil | Wo | Was es tut |
|---|---|---|
| Loader | `crates/victory-loader`, `crates/victory-pe` | Lädt die ausführbare Datei und DLLs des Titels, löst Importe auf |
| HLE | `crates/victory-hle` | Die Systembibliotheken der Konsole (Speicher, Dateien, DirectStorage, Eingabe, Audio, Spielstände, Timer, ...) |
| umem | `greenfield/umem`, `greenfield/wine/umem-*` | Der Speicher des Titels *ist* Grafikspeicher, an den Adressen der Konsole: keine Kopien pro Bild |
| vkback | `greenfield/vkback`, `greenfield/wine/vkback-unix` | Der Renderer: zeichnet die Befehlslisten des Titels direkt mit Vulkan auf, auf der Linux-Seite von Wine |
| Shader-Übersetzer | `crates/victory-shader` | Shader-Code der Konsole nach DXIL; [dxil-spirv](https://github.com/HansKristian-Work/dxil-spirv) macht daraus SPIR-V |
| Launcher | `packaging/appimage` | Die AppImage: Proton, Spielordner, Logs, Shader-Vorbereitung, Updates |

## Voraussetzungen

- Linux auf x86-64 mit einer AMD-Karte am RADV-Treiber (Mesa). Der Renderer braucht ein aktuelles Mesa
  (Descriptor-Buffer, Mesh-Shader, Sparse-Buffer, dma-buf-Speicher); der Launcher prüft den Treiber und schreibt ins
  Log, was fehlt. RDNA2 oder neuer.
- Steam mit **Proton Experimental** (Bibliothek, Tools). Andere Proton-Versionen sind wählbar; mit Experimental
  wird der Renderer gebaut und getestet.
- `python3` (braucht Proton). Optional: `vulkan-tools` (Treiberdetails im Log), MangoHud (Overlay).
- Deine eigene Kopie des Titels (sein Ordner mit der ausführbaren Datei).
- Genug Speicher: Auf dem Referenzsystem belegt der Titel etwa 11 GB, davon etwa 3 GB auf der Karte. Der Launcher
  schreibt RAM, Swap, VRAM und die GTT-Größe der Karte ins Log.

## Die AppImage benutzen

1. `Leonuesen-X2-x86_64.AppImage` unter [Releases](../../releases) herunterladen, ausführbar machen, starten.
2. Der erste Start übernimmt Spielordner und Spielstände von Leonuesen Dark (der D3D12-Linie) als Kopie, wenn es
   installiert ist; sonst fragt er nach dem Spielordner. Bei mehreren Proton-Versionen fragt er, welche.
3. Das Startfenster zeigt Spielordner, Proton, die Einstellungen und ein neueres Release, wenn es eins gibt
   (Download, SHA-256-Prüfung, Neustart; Einstellungen, Spielstände, Shader und Logs bleiben). **F1** im Spielfenster
   öffnet dieselben Einstellungen, während das Spiel läuft; „Neu starten“ startet es mit ihnen neu.
4. **Resizable BAR** sollte an sein (BIOS: „Above 4G Decoding“ und „Re-Size BAR Support“, CSM aus). Der Renderer legt
   den Spielspeicher, den die Karte ständig liest, nur dann in den VRAM, wenn der Prozessor den ganzen VRAM sehen
   kann; sonst bleibt alles im RAM und die Karte holt es über PCIe. Der Launcher sagt, was bei dir gilt.

| Einstellung (Startfenster, F1) | Auswahl |
|---|---|
| Konsole | **Series S** (Standard: weniger Last für die Karte, weniger Speicher) oder Series X (volle Grafik) |
| Bildgröße fürs Spiel | **1080p** (Standard) oder 4K |
| Spielgrafik | **Minimal** (Standard: weniger ferne Objekte und Gras), Niedrig, wie im Spiel |
| Fenster | **Fenster** bis 1600x900 oder Vollbild |
| Leistungsanzeige | MangoHud **an** (Standard) oder aus |

Logs: `~/.local/share/leonuesen-x2/logs` (auch neben der AppImage verlinkt als `Leonuesen-X2-master.log` und
`Leonuesen-X2-logs/`). Jeder Start schreibt ein Master-Log und einen Lauf-Ordner mit dem `vk.log` des Renderers;
am Ende des Master-Logs steht die Bildrate zusammengefasst. **F9** im Spielfenster markiert einen Moment (eine Zeile
im `vk.log` und ein Screenshot im Lauf-Ordner). `--report` packt Logs und den letzten Lauf-Ordner in ein Archiv.

| Befehl | Wirkung |
|---|---|
| (keiner) | Update-Prüfung, dann das Spiel |
| `--setup` | Spielordner und Proton neu wählen |
| `--run` | Das Spiel ohne Startfenster und Update-Prüfung |
| `--update`, `--report`, `--log`, `--version` | Nur Update, Bericht-Archiv, letztes Log zeigen, Version |

| Umgebung | Wirkung |
|---|---|
| `LEONUESEN_CONSOLE=series-s\|series-x` | Die Konsole, als die der Titel läuft (Standard Series S) |
| `LEONUESEN_DISPLAY=4k` | Dem Titel wird ein Bildschirm mit 3840x2160 gemeldet (Standard 1920x1080) |
| `LEONUESEN_FULLSCREEN=1` | Das Fenster so groß wie der Bildschirm (Standard höchstens 1600x900) |
| `LEONUESEN_GRAPHICS=maximal\|performance\|game` | Die Grafikeinstellungen des Titels (Standard `maximal`: weniger ferne Objekte, keine Bewegungsunschärfe) |
| `LEONUESEN_HUD=0` | Kein MangoHud-Overlay |
| `LEONUESEN_WARM=0` | Keine Shader-Vorbereitung vor dem Start |
| `LEONUESEN_LAT=1` | Die Latenz-Aufzeichnung des Renderers im Lauf-Ordner (`greenfield/tools/frec/frames.py`) |
| `VICTORY_OWN_UPSCALER=0` | Der Titel wählt seinen Upscaler selbst (Standard: seinen eigenen, auch auf Series S; der FidelityFX-Upscaler der Konsole läuft hier nicht) |
| `LEONUESEN_PROTON=<Ordner>`, `LEONUESEN_NO_UPDATE=1`, `LEONUESEN_DEBUG=1` | Proton-Ordner, keine Update-Prüfung, ausführliches Log |

In der Umgebung gesetzte Einstellungen gelten beim Start vor denen des Startfensters. Die AppImage enthält die
festen Tabellen des BCPack-Formats so, wie VIctory sie mitliefert (VIctorys
`docs/asset-policy.md`, „The one exception“); dieses Repository enthält sie nicht.

## Bauen

Der Workflow `.github/workflows/appimage.yml` baut alles und packt die AppImage; ein Push auf
`release/vX.Y.Z-test.N` veröffentlicht sie als Release. Lokal funktionieren die Skripte von VKtory weiter (Befehle
oben im englischen Teil). Tests ohne Grafikkarte ebenfalls oben. Die Regeln für den Code sind die von VKtory:
[docs/AGENTS.md](docs/AGENTS.md). Stand, Messungen und Plan dieses Forks: [docs/HANDOVER.md](docs/HANDOVER.md).

## Mitmachen

Issues und Pull Requests sind willkommen. Bitte ohne Spielinhalte: keine Screenshots, Videos, Spieldateien,
Shader-Dumps oder Mitschnitte, keine Handlung, Figuren oder Orte. Probleme bitte technisch beschreiben (Szene, was
falsch gezeichnet wird, Bildzeiten, Logs mit unseren eigenen Meldungen). Änderungen, die jeder Karte helfen, gehören
zu VKtory, ein Thema pro Pull Request.

## Lizenz

GPL-3.0-or-later wie VIctory und VKtory. Siehe [LICENSE](LICENSE); Mitwirkende stehen in [CREDITS.md](CREDITS.md).
