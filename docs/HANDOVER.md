# Übergabe für neue Sitzungen (Stand 30.11.2026, v0.1.0-test.1)

Leonuesen X2 = Fork von VKtory (vktory6/VKtory, direkter Vulkan-Renderer vkback + umem, Fork von VIctory) mit
AppImage, Launcher und Updates, angepasst an die Karte des Besitzers: AMD RX 6600 (RDNA2, 8 GB), Intel i7-14700KF,
Linux, Proton. Daneben läuft weiter **Leonuesen Dark** (elkarbeenus/Dark-Victory-RX6600-I714700KF-VI), die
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

## Stand v0.1.0-test.1
- Code = VKtory main 2bc30ab (inkl. PR #4: Deskriptoren bis 64 Byte für RDNA2, „bootet und rendert auf RX 6800“)
  + Packaging. Kein Eingriff in Renderer/HLE. Ungetestet auf RX 6600 / 8 GB.
- Referenzzahlen von VKtory (RX 9070 XT 16 GB, Ryzen 7 5800X, 32 GB): Boot-Szene 23,1 fps, Gefängnis 22-23 fps,
  Haus-Szene im Stand 17,4-19,1 fps (Renderer-CPU ~55 ms, GPU ~43 ms pro Bild), VRAM-Spitze 12,7-12,9 GB,
  Titelspeicher ~11 GB (3 GB im VRAM). Ihr alter D3D12-Weg: 62-68 ms (80-85 % Speicherabgleich).
- Dark zum Vergleich (gleiche Haus-Szene, RX 6600): 8-9 echte fps, Vorbereitung 82-86 ms.

## Offene Fragen und Plan
1. test.1: Läuft es auf der RX 6600 mit dem Mesa des Besitzers? Fehlende Erweiterungen stehen im Log (System-Teil).
   Erster Start übersetzt Shader live (Overlay), danach Warm-Schritt.
2. VRAM 8 GB: `TITLE_VRAM_MAX` (victory-hle umem.rs) ist fest 3,5 GB für 16-GB-Karten. umem lässt 1 GB Luft und
   weicht nach GTT aus, Texturen weichen ebenfalls nach GTT aus. Mit dem Log prüfen, ob/wo es ausweicht; ggf. den
   Wert an die VRAM-Größe binden.
3. Series S (weniger Speicher, kleinere Auflösung, in Dark validiert): vkback nimmt Series X an
   (greenfield/frame/src/tiling.rs `SERIES_S = false`; die XOR-Tiling-Tabellen unterscheiden sich). Erst durchreichen
   (Konsole von der PE-Seite an vkback), dann `--console series-s` mit dem Upscaler-Patch aus Dark
   (victory-game KnownBuild patches) anbieten.
4. View-Tree-wineserver aus Dark als A/B (Wine-Bug 60868, viele Views pro Bild).
5. Messen wie Dark: Haus → Auto → fahren, Vergleich mit Dark test.35.

## Messungen
- Noch keine auf der RX 6600.
