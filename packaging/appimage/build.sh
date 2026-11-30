#!/usr/bin/env bash
# Packs Leonuesen-X2-x86_64.AppImage from the built parts:
#   packaging/appimage/build.sh <parts dir> <version> [out dir]
# <parts dir> holds what the workflow built (.github/workflows/appimage.yml):
#   victory.exe                    the PE side (loader, HLE), diagnostics build as tools/build.sh makes it
#   libvkback_unix.so              the Unix side (vkback + umem), loaded by the PE side through Wine's unixlib
#   translate-dir, rect-gs         the shader translator (rect-gs must lie beside translate-dir)
#   vk-store                       the shader store tool (the launcher's warm step)
#   dxil-probe                     DXIL -> SPIR-V (tools/build-dxil-probe.sh), its RUNPATH $ORIGIN/../lib
#   libdxil-spirv-c-shared.so.N    dxil-spirv's library for dxil-probe, under its SONAME
#   bcpack-tables.bin              the BCPack format's constant tables (VICTORY_BCPACK_TABLES)
#   leonuesen-x2-menu              the start window and F1 menu (packaging/menu); without it the
#                                  launcher asks with dialogs
# Needs appimagetool on PATH or APPIMAGETOOL=<path>.
set -euo pipefail
parts="$1"; version="$2"; out="${3:-.}"
here="$(cd "$(dirname "$0")" && pwd)"
dir="$(mktemp -d)/LeonuesenX2.AppDir"
mkdir -p "$dir/bin" "$dir/lib" "$dir/share"
need() { [[ -f "$parts/$1" ]] || { echo "missing part: $parts/$1" >&2; exit 1; }; }
for f in victory.exe libvkback_unix.so translate-dir rect-gs vk-store dxil-probe bcpack-tables.bin; do need "$f"; done
compgen -G "$parts/libdxil-spirv-c-shared.so*" >/dev/null || { echo "missing part: $parts/libdxil-spirv-c-shared.so*" >&2; exit 1; }
cp "$here/AppRun.sh" "$dir/AppRun"
chmod 755 "$dir/AppRun"
cp "$parts/victory.exe" "$dir/bin/"
for f in translate-dir rect-gs vk-store dxil-probe; do cp "$parts/$f" "$dir/bin/$f"; chmod 755 "$dir/bin/$f"; done
cp "$parts/libvkback_unix.so" "$parts"/libdxil-spirv-c-shared.so* "$dir/lib/"
cp "$parts/bcpack-tables.bin" "$dir/share/"
if [[ -f "$parts/leonuesen-x2-menu" ]]; then
	cp "$parts/leonuesen-x2-menu" "$dir/bin/"
	chmod 755 "$dir/bin/leonuesen-x2-menu"
else
	echo "note: no leonuesen-x2-menu in $parts; the launcher asks with dialogs" >&2
fi
cat >"$dir/leonuesen-x2.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Leonuesen X2
Comment=Runs an Xbox Series title through Proton on a direct Vulkan renderer
Exec=AppRun
Icon=leonuesen-x2
Terminal=false
Categories=Game;
DESKTOP
cat >"$dir/leonuesen-x2.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#ff5f8f"/>
      <stop offset="1" stop-color="#3cc8ff"/>
    </linearGradient>
  </defs>
  <rect width="256" height="256" rx="48" fill="#14121c"/>
  <circle cx="128" cy="128" r="84" fill="none" stroke="url(#g)" stroke-width="14"/>
  <path d="M86 76 v104 h60" fill="none" stroke="#ffffff" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M150 92 l36 48 M186 92 l-36 48" fill="none" stroke="url(#g)" stroke-width="14" stroke-linecap="round"/>
</svg>
SVG
# The repository the AppImage updates from: where it is built
# (GITHUB_REPOSITORY in the workflow).
echo "${GITHUB_REPOSITORY:-elkarbeenus/Leon-sen-x2-}" >"$dir/lib/REPO"
echo "update source: $(cat "$dir/lib/REPO")"
echo "$version" >"$dir/VERSION"
[[ -f "$parts/commit.txt" ]] && cp "$parts/commit.txt" "$dir/COMMIT"
cp "$here/../../LICENSE" "$dir/LICENSE"
cp "$here/../../CREDITS.md" "$dir/CREDITS.md"
mkdir -p "$out"
ARCH=x86_64 "${APPIMAGETOOL:-appimagetool}" --no-appstream "$dir" "$out/Leonuesen-X2-x86_64.AppImage"
(cd "$out" && sha256sum Leonuesen-X2-x86_64.AppImage >Leonuesen-X2-x86_64.AppImage.sha256)
echo "built $out/Leonuesen-X2-x86_64.AppImage ($version)"
