# Übergabe für neue Sitzungen (Stand 30.11.2026, v0.1.0-test.4)

Leonuesen X2 = Fork von VKtory (vktory6/VKtory, direkter Vulkan-Renderer vkback + umem, Fork von VIctory) mit
AppImage, Launcher und Updates, angepasst an die Karte des Besitzers. Sein Testrechner (Log 30.11.): SteamOS 3.9.5,
Ryzen 7 5800X3D, RX 6600 XT-Klasse (Navi 23, 8 GB, PCIe x8), 31 GB RAM, Mesa 26.2-devel, **Resizable BAR aus**. Daneben läuft weiter **Leonuesen Dark** (elkarbeenus/Dark-Victory-RX6600-I714700KF-VI), die
D3D12-Linie (vkd3d-proton). Ziel beider: native 30 fps stabil. Mit dem Besitzer immer auf Deutsch sprechen.

## Feste Regeln (immer einhalten)
- Niemals Spieldaten in Commits, Issues oder PRs: keine Archive, Programme, Shader, Texturen, Audio, keine Logs oder
  Berichte, die sie zitieren. `cargo xtask policy` prüft den Baum (CI).
- Keine Schlüssel, keine Entschlüsselung, keine Schutz-Umgehung. Nichts online (keine Xbox-Live- oder Publisher-Dienste).
- „Reparieren, nicht abschalten“, „nicht verschlimmbessern“. Code-Bezeichner nicht umbenennen.
- Doku neutral, ohne Spielnamen. README zweisprachig EN/DE, professionell, keine echten IPs, keine Hinweise auf
  Spielkopien.
- Die Code-Regeln von VKtory gelten auch hier: docs/AGENTS.md (jeder Schalter mit Besitzer/Grund/Entfernbedingung
  und Eintrag in greenfield/tools/policy/toggles.txt, keine stillen Auslassungen, messen vor Ursachen nennen ...).
- Übernahmen aus anderen Forks nur einzeln und abschaltbar. Upstream (VKtory) wird gemergt, siehe unten.
- Keine Builds für Kleinigkeiten. Die Testzeit des Besitzers ist knapp: wenige, gezielte Testbitten.
- Diese Datei bei jedem Build aktualisieren (Stand, Messwerte, Plan), dazu README (EN/DE).
- Pull Requests zu VKtory oder anderen fremden Repos nur mit OK des Besitzers.
- Commits enden mit `Co-Authored-By:` und der Session-Zeile deiner Umgebung.

## Repo, Upstream, Bauen
- Repo: github.com/elkarbeenus/Leon-sen-x2- (Branch main). Upstream: github.com/vktory6/VKtory (main).
- Upstream holen: `git fetch https://github.com/vktory6/VKtory main` und mergen. Unsere eigenen Dateien: README.md,
  der Kopf von CREDITS.md, docs/HANDOVER.md, packaging/, .github/workflows/ (VKtory hat keine Workflows).
- CI (`.github/workflows/ci.yml`, bei Push auf main): Asset-Policy, Tests der reinen Crates, vkback-Bibliothekstests,
  Schalter-Policy, Launcher-Tests. Alles ohne Grafikkarte.
- Release: `git push origin HEAD:refs/heads/release/v0.1.0-test.N` baut die AppImage (~6 min,
  `.github/workflows/appimage.yml`): victory.exe (Windows-Runner, `--profile diag --features diagnostics` wie
  tools/build.sh), libvkback_unix.so, translate-dir, rect-gs, vk-store, dxil-probe (Debian-12-Container, glibc 2.34),
  dxil-spirv am Commit aus tools/build-dxil-probe.sh, Bibliothek unter ihrem SONAME (.so.2). Ältere Test-Releases
  derselben Version werden ersetzt.
- BCPack-Tabellen: VKtory liefert sie nicht mit (VICTORY_BCPACK_TABLES). Die CI holt sie aus dem Dark-Repo
  (bcpack-tables.bin, festgelegter Commit + SHA-256) in die AppImage; im Repo liegen sie nicht.
- Release prüfen: Assets über die REST-API laden, `sha256sum -c`, `--appimage-extract`, Inhalt ansehen.
- Lokal (Linux) bauen geht: stable Rust baut die Linux-Teile, glslc per apt; victory.exe nur über die CI.

## Der Launcher (packaging/appimage/AppRun.sh)
- Startet wie tools/play.sh: Protons Wine direkt (nicht das proton-Skript), WINEDLLOVERRIDES/WINEFSYNC wie
  tools/proton-run.sh, Prefix beim ersten Start per `proton run cmd /c exit`. Proton-Auswahl, wenn mehrere da sind
  (Experimental zuerst); `--setup` fragt neu.
- Erster Start: Spielordner aus `~/.config/leonuesen/launcher.conf` (Dark) und Spielstände aus
  `~/.local/share/leonuesen/data` als Kopie übernommen. Eigene Ordner: `~/.config/leonuesen-x2`,
  `~/.local/share/leonuesen-x2` (logs, prefix, cache, data, shader-store).
- Vor dem Start: Grafik-Voreinstellung des Titels (settings.xml, `maximal` wie Dark) und `vk-store warm`.
- Pro Start ein Lauf-Ordner `logs/run-*` mit vk.log (wird mit `vk|` ins Master-Log gestreamt), Screenshots per F9.
  Am Ende: Zusammenfassung der „vkback live: X fps“-Zeilen (alle 5 s).
- Standards von test.1: `VICTORY_DISPLAY_MODE=1920x1080` (VKtory meldet sonst 3840x2160; `LEONUESEN_DISPLAY=4k`),
  Fenster höchstens 1600x900, Series X (vkback setzt Series X voraus), Protons eigener wineserver (kein View-Tree wie
  in Dark), kein `VICTORY_POOL_NO_ASSERT` (VKtory braucht es nicht), MangoHud wenn installiert.

## Stand v0.1.0-test.4
- test.4 = test.3 + **Upscaler-Patch aus Dark** für Series S: victory-game `KNOWN_BUILDS` (Build b99f876b…, zwei
  `CodePatch` „upscaler choice“ → `mov eax,6; ret`), victory-loader `PreparedImage::patch` + eigener Dateiname für die
  gepatchte Kopie, run.rs `apply_title_patches` (`VICTORY_OWN_UPSCALER=0` / `VICTORY_TITLE_PATCHES=0`: aus;
  `VICTORY_TITLE_PATCH=<rva>:<alt>:<neu>`). Grund: test.3 (Series S) wollte `amd_fidelityfx_upscaler_xbox.dll`
  nachladen, die Host-Policy lehnte ab → Welt schwarz, nur UI/Pausenmenü sichtbar.

## Messung test.3 (30.11., Series S, 1080p, Vollbild, ReBAR aus)
- Bild schwarz (s. o.), Pausenmenü sichtbar. Haus: **14,5-14,9 fps, 67-69 ms, GPU 66-70 ms**, ~4.600 Draws
  (Series X in test.1: 9,5-9,9 fps, GPU 100-105 ms). Draußen 11,7-13,3 fps, GPU 71-76 ms, ~7.700 Draws.
  Achtung: ohne Upscaler-Pass gemessen, mit test.4 kommen ein paar ms dazu.
- Textur-Fix wirkt: Budget „VRAM 5636/6819 MB“, „refused (VRAM budget) 10“ (test.1: 55.919). „refills refused“ sind
  gestreamter Speicher (normal).
- Besitzer: Handy-Rad öffnet sich „automatisch“ (RB/B-Hinweis unten rechts); im Log kein F1 → vermutlich ein Anruf
  im Spiel, bei schwarzem Bild nur die UI sichtbar. Mit test.4 prüfen.

## Messung test.4 (30.11. abends, ReBAR aus)
- Series X, Grafik „game“: Patch greift (beide „title patch“-Zeilen), Bild dunkel, Haut schwarz: wieder 43.676
  Texturen abgelehnt, VRAM 6.641/6.507 MB, GTT 13.410/15.194 MB (über der GTT-Linie: Titelspeicher im GTT ohne ReBAR).
  10,4-11,1 fps, GPU 91-98 ms. → Series X passt ohne ReBAR auf 8 GB nicht.
- Series S, Grafik „game“: **Welt schwarz, nur UI** trotz Patch (kein FidelityFX-Nachladen mehr). 17,2-18,3 fps,
  55-58 ms, GPU 55-57 ms, 4.400-4.600 Draws; Speicher ok (abgelehnt 33, VRAM 5.380/6.698). Ursache offen. Spur
  (unbewiesen): texback kann zwei 256x256-Texturen fmt 41 (R32_FLOAT, „render target or depth in an XOR swizzle mode:
  host-rendered, no contents recorded“) nicht in Titelspeicher zurückschreiben (Series X: eine davon, Bild dort nicht
  schwarz). Vermutung: Helligkeit/Belichtung, die der Titel aus Titelspeicher liest. Nächster Schritt: RenderDoc-
  Aufnahme oder gezielter Zähler; Besitzer will nicht weiter blind testen.
- Besitzer: X2 erst wieder mit ReBAR (Series X) oder wenn Series S geklärt ist; Fokus zurück auf Dark (flüssiger).

## Stand v0.1.0-test.3
- test.3 = test.2 + **Textur-Budget für kleine Karten / ohne ReBAR**: vkbacks Texturlinie (residency.rs
  `over_line`) las umems VRAM-Heap (DEVICE_LOCAL|HOST_VISIBLE = ohne ReBAR der 256-MB-Heap): test.1-Log „VRAM 565/256
  MB“, 55.919× „texture refused (VRAM budget)“, GTT ebenfalls über der Linie → Texturen blieben leer = schwarze Haut,
  dunkle Wände (Besitzer-Screenshot). Jetzt: umem `device_local_budget` (alle DEVICE_LOCAL-Heaps summiert); unter
  12 GiB Budget bleibt ein Viertel frei (min. 1 GiB) statt 4 GiB, Reserve für Render-Ziele 3/16 statt 3 GiB. Auf
  16-GB-Karten unverändert. Mit ReBAR zeigt RADV einen Heap → gleich wie vorher.
- Ohne ReBAR bleibt GTT voll mit Titelspeicher (Series X ~11 GB); Series S (7,8 GB) entlastet GTT.

## Stand v0.1.0-test.2
- **Series S für vkback** (Standard im Launcher): Die PE-Seite gibt die Konsole bei umems Init weiter (`OP_INIT` a4,
  codes.rs), vkback-unix setzt damit `frame::tiling::set_series_s` (vorher fest `SERIES_S = false`: nur die
  XOR-Tabellen von `SW_64KB_R_X` unterscheiden sich). Launcher: `victory.exe run ... --console series-s|series-x`
  (`LEONUESEN_CONSOLE`). Auf Series S nutzt der Titel die FidelityFX-DLL der Konsole (Tabellen nur für 1920x1080
  Ausgabe, Dark ffx.rs) → Bild 1080p lassen. Ungetestet auf vkback; Fallback Series X im F1-Menü.
- **Startfenster und F1-Menü** (packaging/menu, egui, Look von Dark): Konsole, Bildgröße, Spielgrafik, Fenster,
  MangoHud; menu.conf in ~/.config/leonuesen-x2; Umgebung gewinnt beim Start. F1: victory-hle gameinput
  `launcher_key` schreibt `F1` in `VICTORY_LAUNCHER_KEYS` (Poll-Thread), der Launcher beobachtet die Datei. „Neu
  starten“ = wineserver -k + Neustart-Schleife in `play()`. Ohne Fenster: kdialog/zenity.
- **Resizable-BAR-Hinweis** im Startfenster (bzw. Dialog). Grund: umem nimmt für VRAM den Typ DEVICE_LOCAL|HOST_VISIBLE;
  ohne ReBAR liegt der im 256-MB-Heap, `can_grow` (Budget − Nutzung ≥ Größe + 1 GiB) schlägt immer fehl → test.1-Log:
  „VRAM full (0 MiB held)“, „vram 0 blocks 0 MB, gtt … 4,6 GB“. Alles über PCIe x8.
- CI: zusätzlich Windows-Job (victory.exe + `cargo test -p victory-hle --features diagnostics --lib gameinput`; ohne das Feature baut victory-gpu im Testmodus nicht, upstream), Menü-Tests im Linux-Job.

## Messung test.1 (30.11., Besitzer, Series X, 1080p, ReBAR aus, Proton 11.0)
- Lief 9:40 min stabil. Erster Start: Shader live übersetzt (Zähler „Compiling shaders N/N+1“ = gefundene Shader).
- Haus innen ~9,5-9,9 fps: 100-105 ms/Bild, davon 100-106 ms auf der GPU, Vorbereitung (Aufzeichnen) 40-55 ms,
  ~4.700 Draws, ~3.700 Dispatches. Draußen 6,5-7,9 fps: 125-165 ms GPU, 8.000-11.600 Draws. MangoHud: GPU 98 %.
  → GPU-gebunden. VRAM 7,0 GB, RAM 25,8 GB.
- Renderer-Prüfungen: 32× „buffer view not on 4 bytes over no title memory“ (upstream bekannt, parity.md),
  10× „lane branches stayed per lane“ (waterfall/descriptor; kann Licht/Schatten verfälschen; upstream prüfen).
- Besitzer: „rendering nicht richtig“ (dunkler Innenraum) – Details offen.

## Stand v0.1.0-test.1
- Code = VKtory main 8a3cb80 (inkl. PR #4: Deskriptoren bis 64 Byte für RDNA2, „bootet und rendert auf RX 6800“)
  + Packaging. Kein Eingriff in Renderer/HLE. Ungetestet auf RX 6600 / 8 GB.
- Referenzzahlen von VKtory (RX 9070 XT 16 GB, Ryzen 7 5800X, 32 GB): Boot-Szene 23,1 fps, Gefängnis 22-23 fps,
  Haus-Szene im Stand 17,4-19,1 fps (Renderer-CPU ~55 ms, GPU ~43 ms pro Bild), VRAM-Spitze 12,7-12,9 GB,
  Titelspeicher ~11 GB (3 GB im VRAM). Ihr alter D3D12-Weg: 62-68 ms (80-85 % Speicherabgleich).
- Dark zum Vergleich (gleiche Haus-Szene, RX 6600): 8-9 echte fps, Vorbereitung 82-86 ms.

## Offene Fragen und Plan
1. test.2 messen: Series S gegen test.1 (Series X) an derselben Stelle; Bild prüfen (FidelityFX der Konsole).
2. ReBAR: Besitzer schaltet es ggf. im BIOS an → dann liegt Titelspeicher im VRAM (bis 3,5 GB, 1 GB Luft).
   Danach prüfen, ob 8 GB reichen oder `TITLE_VRAM_MAX` an die VRAM-Größe gebunden werden muss.
3. Ohne ReBAR: GPU-only-Titelspeicher (Ansichten 0x800, `pool_view_gpu_only`) könnte in nicht-sichtbaren VRAM
   (DEVICE_LOCAL ohne HOST_VISIBLE) – größerer umem-Umbau, erst messen, wie viel GPU-only ist (Log: „both“ überwiegt).
4. F1-Menü erweitern: Einstellungen, die vkback live nehmen kann (z. B. VSync, Overlay-Details).
5. View-Tree-wineserver aus Dark als A/B (Wine-Bug 60868).
6. Die 10 „lane branches stayed per lane“-Programme mit upstream abgleichen (Übersetzer).
7. Ideen aus Forks (30.11. gelesen, D3D12-Linie, Windows-first):
   - eikkapine/victory-amd 803a301: ohne Platz Texturen ohne die größten Mip-Stufen hochladen („unscharf statt
     schwarz“, `VICTORY_PRESSURE_LEVELS`), Stufen später nachladen → für vkback als eigenes Prinzip, falls nach
     test.3 noch „texture refused“ im Log steht. 2dc89da: Kopien 30 s unbenutzt freigeben (VRAM 11,7 → 11,1 GB).
   - readmet3xt-lab/foxhound v0.8.2: `VICTORY_SUBMIT_SPLIT`, `VICTORY_ASK_FIRST`/`VICTORY_OFF_LINE`,
     `VICTORY_CARD_BATCH`, Meeres-Höhenkarte je Konsole getiled (7e776fd) → Kandidaten für Dark, nicht für vkback.

## Messungen
- Noch keine auf der RX 6600.
