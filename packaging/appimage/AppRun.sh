#!/usr/bin/env bash
# Leonuesen X2 launcher for Linux / SteamOS: the title on the direct Vulkan
# renderer (vkback, umem) through Proton.
#
# On every start it
#   1. writes a master log of everything it does (system, Vulkan driver,
#      Proton, commands, the program's and the renderer's output) to
#      ~/.local/share/leonuesen-x2/logs,
#   2. checks the GitHub releases of the repository it was built in for a
#      newer AppImage and offers the update (download, SHA-256 check,
#      replace, restart),
#   3. asks once for the game folder and the title's executable (taken over
#      from Leonuesen Dark's settings when they are there) and for the
#      Proton to use, if there is more than one,
#   4. translates the shaders earlier runs recorded (the shader store's warm
#      step: seconds once it is filled, minutes after an update),
#   5. starts the title, and at the end writes the frame rates of the run
#      into the log.
#
# Commands: (none) | --setup | --run | --update | --report | --log |
#           --version | --help
#   --setup asks again for the game folder and the Proton.
#   --report packs the logs and the last run's folder into one archive.
# Environment: LEONUESEN_NO_UPDATE=1, LEONUESEN_DEBUG=1 (debug log level),
#              LEONUESEN_PROTON=<Proton folder or its proton script>,
#              LEONUESEN_REPO=<owner/repo>, LEONUESEN_NO_TERMINAL=1,
#              LEONUESEN_DISPLAY=4k (the title is told a 3840x2160 display,
#              as the upstream reference runs; default: 1920x1080),
#              LEONUESEN_FULLSCREEN=1 (the window as large as the screen;
#              default: at most 1600x900, the picture as the title renders
#              it), LEONUESEN_HUD=0 (no MangoHud overlay),
#              LEONUESEN_GRAPHICS=maximal|performance|game (the title's own
#              graphics settings; default: maximal, as Leonuesen Dark),
#              LEONUESEN_WARM=0 (no warm step before the start),
#              LEONUESEN_LAT=1 (the renderer's latency trace in the run's
#              folder, for greenfield/tools/frec/frames.py).

set -u

HERE="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
APP="Leonuesen X2"
# The repository whose releases update this AppImage: the one it was built
# in (lib/REPO, written by build.sh).
REPO="${LEONUESEN_REPO:-$(head -n 1 "$HERE/lib/REPO" 2>/dev/null || true)}"
REPO="${REPO:-elkarbeenus/Leon-sen-x2-}"
ASSET="Leonuesen-X2-x86_64.AppImage"
VERSION="$(cat "$HERE/VERSION" 2>/dev/null || echo v0.0.0-dev)"
BIN="$HERE/bin"
LIB="$HERE/lib"

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/leonuesen-x2"
DATA_ROOT="${XDG_DATA_HOME:-$HOME/.local/share}/leonuesen-x2"
CONF="$CONFIG_DIR/launcher.conf"
LOG_DIR="$DATA_ROOT/logs"
PREFIX="$DATA_ROOT/prefix"
CACHE="$DATA_ROOT/cache"
SAVES="$DATA_ROOT/data"
STORE="$DATA_ROOT/shader-store"
# Leonuesen Dark (the D3D12 line): its settings and saves are taken over
# on the first start, as a copy.
DARK_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/leonuesen/launcher.conf"
DARK_SAVES="${XDG_DATA_HOME:-$HOME/.local/share}/leonuesen/data"

# ---------------------------------------------------------------------------
# Version comparison (kept free of side effects so the tests can source it).
# Tags: v1.2.3 (release), v1.2.3-test.4 (test build of 1.2.3, older than the
# release), anything else (a local dev build) counts as the oldest of its base.

version_key() {
	local v="${1#v}" base rest test=0 kind=2
	base="${v%%[-+ ]*}"
	rest="${v#"$base"}"
	if [[ "$rest" =~ ^-test\.([0-9]+)$ ]]; then
		kind=1
		test="${BASH_REMATCH[1]}"
	elif [[ -n "$rest" ]]; then
		kind=0
	fi
	[[ "$base" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || base=0
	local IFS=.
	read -r ma mi pa <<<"$base"
	printf '%05d%05d%05d%d%05d\n' "$((10#${ma:-0}))" "$((10#${mi:-0}))" "$((10#${pa:-0}))" "$kind" "$((10#$test))"
}

# True when $2 is newer than $1.
version_newer() {
	[[ "$(version_key "$2")" > "$(version_key "$1")" ]]
}

# "v0.3.3-test.7" -> "v0.3.3 test 7"
version_label() {
	local v="$1"
	if [[ "$v" =~ ^(v[0-9.]+)-test\.([0-9]+)$ ]]; then
		echo "${BASH_REMATCH[1]} test ${BASH_REMATCH[2]}"
	else
		echo "$v"
	fi
}

# The Proton folders under the given Steam roots (each holds files/bin/wine
# and a proton script), one per line: Proton Experimental first (what the
# Vulkan renderer is built and tested with), then GE-Proton and the others,
# newest name first.
proton_candidates() {
	local r p all=()
	for r in "$@"; do
		for p in "$r"/*/proton; do
			[[ -x "$p" && -x "$(dirname "$p")/files/bin/wine" ]] && all+=("$(dirname "$p")")
		done
	done
	((${#all[@]})) || return 0
	printf '%s\n' "${all[@]}" | grep -F 'Proton - Experimental' | sort -u
	printf '%s\n' "${all[@]}" | grep -v -F 'Proton - Experimental' | grep -i 'GE-Proton' | sort -u -V -r
	printf '%s\n' "${all[@]}" | grep -v -F 'Proton - Experimental' | grep -v -i 'GE-Proton' | sort -u -V -r
}

# A Proton setting (a folder, or its proton script) as the folder.
proton_dir() {
	local p="$1"
	[[ -f "$p" && "$(basename "$p")" == proton ]] && p="$(dirname "$p")"
	printf '%s' "${p%/}"
}

# The frame rate lines of the renderer's log (vkback live.rs, every 60
# presents or 5 s: "vkback live: 12.3 fps, 81.3 ms/frame median (...)") as
# one summary line: lines, median, lowest and highest fps, median ms.
fps_summary() {
	sed -n 's/.*vkback live: \([0-9.]*\) fps, \([0-9.]*\) ms\/frame median.*/\1 \2/p' "$1" 2>/dev/null |
		sort -n | awk '{ f[NR] = $1; m[NR] = $2 } END {
			if (NR == 0) { print "no frame rate lines"; exit }
			printf "%d lines, median %.1f fps (lowest %.1f, highest %.1f)\n", NR, f[int((NR + 1) / 2)], f[1], f[NR] }'
}

[[ "${LEONUESEN_SOURCE_ONLY:-}" == 1 ]] && return 0

# ---------------------------------------------------------------------------
# Master log

mkdir -p "$CONFIG_DIR" "$LOG_DIR" "$PREFIX" "$CACHE" "$SAVES" "$STORE"
# One file per start: the second and the process id, so two starts in the
# same second never share (and empty) one log.
LOG="$LOG_DIR/master-$(date +%Y%m%d-%H%M%S)-$$.log"
: >"$LOG"
# Held open for the whole run and written through: if the file is deleted or
# replaced meanwhile, nothing is lost, and the end of the run puts it back.
exec 9>>"$LOG"
LOG_INODE="$(stat -c %i "$LOG" 2>/dev/null)"
ln -sfn "$(basename "$LOG")" "$LOG_DIR/master-latest.log"
# Keep the last 15 logs and the last 10 run folders.
ls -1t "$LOG_DIR"/master-2*.log 2>/dev/null | tail -n +16 | xargs -r rm -f
ls -1dt "$LOG_DIR"/run-2* 2>/dev/null | tail -n +11 | xargs -r rm -rf

# Easy to find: next to the AppImage file, a link to the current master log
# and one to the folder with all logs. Drives that cannot hold links (exFAT,
# NTFS) get a copy of the log instead, refreshed when the launcher ends.
NEXT_TO=""
LOG_COPY=""
if [[ -n "${APPIMAGE:-}" && -w "$(dirname "$APPIMAGE")" ]]; then
	NEXT_TO="$(dirname "$APPIMAGE")"
	rm -f "$NEXT_TO/Leonuesen-X2-master.log" 2>/dev/null
	if ! ln -sfn "$LOG" "$NEXT_TO/Leonuesen-X2-master.log" 2>/dev/null; then
		LOG_COPY=1
	fi
	ln -sfn "$LOG_DIR" "$NEXT_TO/Leonuesen-X2-logs" 2>/dev/null || true
fi

publish_log() {
	keep_log
	[[ -n "$LOG_COPY" && -n "$NEXT_TO" ]] && cp -f "$LOG" "$NEXT_TO/Leonuesen-X2-master.log" 2>/dev/null
	return 0
}

keep_log() {
	local now
	now="$(stat -c %i "$LOG" 2>/dev/null)"
	if [[ "$now" != "$LOG_INODE" && -r /proc/$$/fd/9 ]]; then
		printf '[%s] the master log was deleted or replaced during the run; written back from the copy held open\n' "$(date +%H:%M:%S)" >&9
		cat /proc/$$/fd/9 >"$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
		LOG_INODE="$(stat -c %i "$LOG" 2>/dev/null)"
		exec 9>>"$LOG"
	fi
}

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a /dev/fd/9 >&2; }
section() { log "===== $* ====="; }
die() {
	log "ERROR: $*"
	publish_log
	ui_error "$*"
	exit 1
}

# Runs a command, its output into the master log (and the terminal), and
# returns its exit code.
logged() {
	log "\$ $*"
	"$@" 2>&1 | while IFS= read -r line; do
		printf '[%s]   %s\n' "$(date +%H:%M:%S)" "$line"
	done | tee -a /dev/fd/9 >&2
	local rc=${PIPESTATUS[0]}
	log "exit code $rc"
	return "$rc"
}

# ---------------------------------------------------------------------------
# Dialogs: kdialog (SteamOS desktop), zenity, or the terminal.

have() { command -v "$1" >/dev/null 2>&1; }

ui_info() {
	log "INFO: $*"
	if have kdialog; then kdialog --title "$APP" --msgbox "$*"
	elif have zenity; then zenity --info --title "$APP" --text "$*"
	fi
}
ui_error() {
	if have kdialog; then kdialog --title "$APP" --error "$*"
	elif have zenity; then zenity --error --title "$APP" --text "$*"
	fi
}
ui_yesno() {
	log "QUESTION: $*"
	local rc
	if have kdialog; then kdialog --title "$APP" --yesno "$*"; rc=$?
	elif have zenity; then zenity --question --title "$APP" --text "$*"; rc=$?
	elif [[ -t 0 ]]; then read -r -p "$* [y/N] " a; [[ "$a" == [yYjJ]* ]]; rc=$?
	else rc=1
	fi
	log "answer: $([[ $rc == 0 ]] && echo yes || echo no)"
	return "$rc"
}
ui_folder() {
	if have kdialog; then kdialog --title "$1" --getexistingdirectory "$HOME"
	elif have zenity; then zenity --file-selection --directory --title "$1"
	else read -r -p "$1: " p; echo "$p"
	fi
}
ui_file() {
	if have kdialog; then kdialog --title "$1" --getopenfilename "$2" "*.exe"
	elif have zenity; then zenity --file-selection --title "$1" --filename "$2/" --file-filter="*.exe"
	else read -r -p "$1: " p; echo "$p"
	fi
}
# ui_pick <title> <default> <item>...: one of the items (the default
# preselected); empty when cancelled.
ui_pick() {
	local title="$1" def="$2" i n=0
	shift 2
	if have kdialog; then
		local -a args=()
		for i in "$@"; do args+=("$i" "$i" "$([[ "$i" == "$def" ]] && echo on || echo off)"); done
		kdialog --title "$APP" --radiolist "$title" "${args[@]}"
	elif have zenity; then
		local -a args=()
		for i in "$@"; do args+=("$([[ "$i" == "$def" ]] && echo TRUE || echo FALSE)" "$i"); done
		zenity --list --radiolist --title "$APP" --text "$title" --column "" --column "Proton" --width 700 --height 360 "${args[@]}"
	elif [[ -t 0 ]]; then
		echo "$title" >&2
		for i in "$@"; do n=$((n + 1)); echo "  $n) $i" >&2; done
		local k
		read -r -p "[1-$n, Enter: $def] " k
		if [[ "$k" =~ ^[0-9]+$ ]] && ((k >= 1 && k <= $#)); then echo "${!k}"; else echo "$def"; fi
	else
		echo "$def"
	fi
}

# Double-clicked from the file manager: show the work in a terminal window
# (it is in the master log either way).
if [[ ! -t 2 && -z "${LEONUESEN_NO_TERMINAL:-}" && -z "${LEONUESEN_IN_TERMINAL:-}" ]]; then
	for term in konsole gnome-terminal xterm; do
		if have "$term"; then
			export LEONUESEN_IN_TERMINAL=1
			self="${APPIMAGE:-$0}"
			case "$term" in
			konsole) exec konsole --hold -e "$self" "$@" ;;
			gnome-terminal) exec gnome-terminal -- "$self" "$@" ;;
			xterm) exec xterm -hold -e "$self" "$@" ;;
			esac
		fi
	done
fi

# ---------------------------------------------------------------------------
# Settings

GAME_DIR=""
TITLE_EXE=""
PROTON=""
FIRST_START=""
if [[ -f "$CONF" ]]; then
	# shellcheck disable=SC1090
	. "$CONF"
else
	FIRST_START=1
fi
[[ -n "${LEONUESEN_PROTON:-}" ]] && PROTON="$LEONUESEN_PROTON"

save_conf() {
	{
		echo "# Leonuesen X2 launcher settings"
		printf 'GAME_DIR=%q\n' "$GAME_DIR"
		printf 'TITLE_EXE=%q\n' "$TITLE_EXE"
		printf 'PROTON=%q\n' "$PROTON"
	} >"$CONF"
	log "settings saved to $CONF"
}

# /home/deck/x -> Z:\home\deck\x (Wine maps Z: to /)
winpath() { printf 'Z:%s' "${1//\//\\}"; }

# The first start takes over Leonuesen Dark's game folder (its settings
# file) and copies its saves and the title's settings, if there are any.
take_over_dark() {
	[[ -n "$FIRST_START" ]] || return 0
	section "First start"
	if [[ -f "$DARK_CONF" ]]; then
		local g t
		g="$(GAME_DIR="" TITLE_EXE=""; . "$DARK_CONF" 2>/dev/null; printf '%s' "$GAME_DIR")"
		t="$(GAME_DIR="" TITLE_EXE=""; . "$DARK_CONF" 2>/dev/null; printf '%s' "$TITLE_EXE")"
		if [[ -d "$g" && -f "$t" ]]; then
			GAME_DIR="$g" TITLE_EXE="$t"
			log "game folder taken over from Leonuesen Dark ($DARK_CONF): $GAME_DIR"
		fi
	fi
	if [[ -d "$DARK_SAVES" && -z "$(ls -A "$SAVES" 2>/dev/null)" ]]; then
		cp -a "$DARK_SAVES"/. "$SAVES"/ 2>/dev/null &&
			log "saves and the title's settings copied from Leonuesen Dark ($DARK_SAVES, $(du -sh "$SAVES" 2>/dev/null | cut -f1)); Leonuesen Dark's own stay as they are"
	fi
	save_conf
}

# ---------------------------------------------------------------------------
# System report

# Device extensions and features the renderer needs or uses (umem lib.rs,
# vkback dev.rs), as the driver reports them.
VK_NEEDED=(VK_KHR_external_memory_fd VK_EXT_external_memory_dma_buf VK_EXT_descriptor_buffer VK_EXT_mesh_shader
	VK_EXT_fragment_shader_interlock VK_KHR_shader_maximal_reconvergence VK_KHR_shader_quad_control
	VK_EXT_conservative_rasterization VK_EXT_custom_border_color VK_EXT_memory_budget)

system_report() {
	section "$APP $(version_label "$VERSION")"
	log "AppImage: ${APPIMAGE:-not run as AppImage ($HERE)}"
	log "master log: $LOG (launcher process $$)"
	[[ -n "$NEXT_TO" ]] && log "also next to the AppImage: Leonuesen-X2-master.log and Leonuesen-X2-logs/"
	log "update source: github.com/$REPO"
	section "System"
	log "kernel: $(uname -srm)"
	[[ -r /etc/os-release ]] && log "os: $(. /etc/os-release; echo "${PRETTY_NAME:-?} (${VERSION_ID:-?})")"
	log "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //') ($(nproc) threads)"
	grep -qw avx2 /proc/cpuinfo && log "cpu: AVX2 yes" || log "cpu: AVX2 NO (required)"
	log "memory: $(awk '/MemTotal/{printf "%.1f GiB", $2/1048576}' /proc/meminfo) total, $(awk '/MemAvailable/{printf "%.1f GiB", $2/1048576}' /proc/meminfo) available; swap $(awk '/SwapTotal/{printf "%.1f GiB", $2/1048576}' /proc/meminfo)"
	if have lspci; then
		lspci 2>/dev/null | grep -Ei 'vga|3d|display' | while read -r l; do log "gpu: $l"; done
	fi
	local card vram vis gtt
	for card in /sys/class/drm/card[0-9]; do
		[[ -r "$card/device/mem_info_vram_total" ]] || continue
		vram=$(cat "$card/device/mem_info_vram_total")
		log "gpu: $(basename "$card") VRAM $(awk -v b="$vram" 'BEGIN{printf "%.1f GiB", b/1073741824}')"
		# Title memory the card does not hold lives in GTT (system memory
		# the card reads over the bus); the kernel's GTT size limits it.
		if [[ -r "$card/device/mem_info_gtt_total" ]]; then
			gtt=$(cat "$card/device/mem_info_gtt_total")
			log "gpu: $(basename "$card") GTT $(awk -v b="$gtt" 'BEGIN{printf "%.1f GiB", b/1073741824}') (the upstream reference system holds about 9 GB of title memory there)"
		fi
		if [[ -r "$card/device/mem_info_vis_vram_total" ]]; then
			vis=$(cat "$card/device/mem_info_vis_vram_total")
			if ((vis * 10 >= vram * 9)); then
				log "gpu: $(basename "$card") Resizable BAR on"
			else
				log "gpu: $(basename "$card") Resizable BAR off ($(awk -v b="$vis" 'BEGIN{printf "%.0f MB", b/1048576}') visible to the CPU); the renderer puts the title's write-combined heaps in VRAM, which the CPU then writes through that window"
			fi
		fi
	done
	if have vulkaninfo; then
		local info
		info="$(vulkaninfo 2>/dev/null)"
		vulkaninfo --summary 2>/dev/null | grep -E 'apiVersion|driverName|driverInfo|deviceName' | sed 's/^[[:space:]]*//' | while read -r l; do log "vulkan: $l"; done
		local e missing=()
		for e in "${VK_NEEDED[@]}"; do grep -q "$e" <<<"$info" || missing+=("$e"); done
		if ((${#missing[@]})); then
			log "vulkan: NOT reported by the driver: ${missing[*]} (a newer Mesa may be needed; the renderer names what it misses at start)"
		else
			log "vulkan: all ${#VK_NEEDED[@]} extensions the renderer asks for are there"
		fi
		local line
		for e in sparseResidencyBuffer bufferDeviceAddressCaptureReplay; do
			line="$(grep -m1 -E "^[[:space:]]*$e[[:space:]]*=" <<<"$info" | tr -s ' \t' ' ' | sed 's/^ //')"
			log "vulkan: ${line:-$e not listed}"
		done
	else
		log "vulkan: vulkaninfo not installed (no driver details; on SteamOS/Arch: vulkan-tools)"
	fi
	log "disk: $(df -h "$DATA_ROOT" | awk 'NR==2{print $4" free on "$6}')"
}

# ---------------------------------------------------------------------------
# Proton

STEAM_ROOTS=(
	"$HOME/.steam/steam/steamapps/common"
	"$HOME/.local/share/Steam/steamapps/common"
	"$HOME/.steam/steam/compatibilitytools.d"
	"$HOME/.local/share/Steam/compatibilitytools.d"
	"$HOME/.var/app/com.valvesoftware.Steam/data/Steam/steamapps/common"
	"$HOME/.var/app/com.valvesoftware.Steam/data/Steam/compatibilitytools.d"
)

# Asks which Proton to use when there is more than one (always with
# --setup); one alone is taken without asking.
choose_proton() {
	local -a found
	mapfile -t found < <(proton_candidates "${STEAM_ROOTS[@]}")
	log "Proton found: ${#found[@]}"
	local p
	for p in "${found[@]}"; do log "  $p"; done
	((${#found[@]})) || die "Kein Proton gefunden. Bitte Proton Experimental in Steam installieren (Bibliothek, Tools). / No Proton found; install Proton Experimental in Steam (Library, Tools)."
	if ((${#found[@]} == 1)); then
		PROTON="${found[0]}"
		return 0
	fi
	local def="${found[0]}" pick
	[[ -n "$PROTON" ]] && for p in "${found[@]}"; do [[ "$p" == "$(proton_dir "$PROTON")" ]] && def="$p"; done
	pick="$(ui_pick "Welches Proton? Proton Experimental ist das, womit der Vulkan-Renderer gebaut und getestet wird.
Which Proton? Proton Experimental is what the Vulkan renderer is built and tested with." "$def" "${found[@]}")"
	PROTON="${pick:-$def}"
	log "Proton chosen: $PROTON"
}

setup_proton() {
	section "Proton"
	if [[ "${1:-}" == force || -z "$PROTON" || ! -x "$(proton_dir "$PROTON")/files/bin/wine" ]]; then
		choose_proton
		save_conf
	fi
	PROTON_DIR="$(proton_dir "$PROTON")"
	[[ -x "$PROTON_DIR/files/bin/wine" ]] || die "Proton ohne files/bin/wine: $PROTON_DIR / Proton without files/bin/wine"
	log "using: $PROTON_DIR"
	[[ -r "$PROTON_DIR/version" ]] && log "version: $(cat "$PROTON_DIR/version")"
	export WINEPREFIX="$PREFIX/pfx"
	log "prefix: $PREFIX"
	# A new prefix is made by Proton itself (its default files and DLLs).
	if [[ ! -f "$WINEPREFIX/system.reg" ]]; then
		local client
		for client in "$HOME/.steam/steam" "$HOME/.local/share/Steam"; do
			[[ -d "$client" ]] && break
		done
		have python3 || die "python3 fehlt (Proton braucht es) / python3 is missing (Proton needs it)"
		log "making the prefix (first start, about a minute)"
		STEAM_COMPAT_DATA_PATH="$PREFIX" STEAM_COMPAT_CLIENT_INSTALL_PATH="$client" SteamAppId=0 SteamGameId=0 \
			logged python3 "$PROTON_DIR/proton" run cmd /c exit
		[[ -f "$WINEPREFIX/system.reg" ]] || die "Proton hat kein Prefix angelegt (siehe Log) / Proton made no prefix (see the log)"
	fi
	# As the renderer's own scripts run it (tools/proton-run.sh): Proton's
	# Wine directly, not through the proton script.
	export WINEDLLOVERRIDES="d3d12,d3d12core,dxgi,d3d11,d3d10core=n,b;${WINEDLLOVERRIDES:-}"
	export WINEDEBUG="${WINEDEBUG:--all}"
	export WINEFSYNC=1
	# RADV keeps the pipelines it compiled in Mesa's disk cache (1 GiB by
	# default, the oldest dropped beyond); a cache of its own, up to 16 GiB.
	mkdir -p "$CACHE/mesa"
	export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-$CACHE/mesa}"
	export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-16G}"
	log "Mesa shader cache: $MESA_SHADER_CACHE_DIR (up to $MESA_SHADER_CACHE_MAX_SIZE)"
}

# ---------------------------------------------------------------------------
# Game folder and executable

setup_game() {
	section "Game files"
	if [[ -z "$GAME_DIR" || ! -d "$GAME_DIR" || "${1:-}" == force ]]; then
		ui_info "Bitte wähle den Spielordner.\n\nChoose the game folder."
		GAME_DIR="$(ui_folder "Spielordner / Game folder")"
		[[ -d "$GAME_DIR" ]] || die "Kein gültiger Ordner gewählt / no folder chosen: '$GAME_DIR'"
		TITLE_EXE=""
	fi
	if [[ -z "$TITLE_EXE" || ! -f "$TITLE_EXE" ]]; then
		local exes e
		mapfile -t exes < <(find "$GAME_DIR" -maxdepth 2 -iname '*.exe' -printf '%s\t%p\n' 2>/dev/null | sort -rn | cut -f2)
		log "executables found: ${#exes[@]}"
		for e in "${exes[@]}"; do log "  $e"; done
		if [[ ${#exes[@]} -eq 1 ]]; then
			TITLE_EXE="${exes[0]}"
		else
			ui_info "Bitte wähle die ausführbare Datei des Titels (.exe).\n\nChoose the title's executable (.exe)."
			TITLE_EXE="$(ui_file "Titel-exe / Title executable" "$GAME_DIR")"
		fi
		[[ -f "$TITLE_EXE" ]] || die "Keine exe gewählt / no executable chosen"
	fi
	save_conf
	log "game folder: $GAME_DIR ($(du -sh "$GAME_DIR" 2>/dev/null | cut -f1))"
	log "title executable: $TITLE_EXE ($(stat -c %s "$TITLE_EXE" 2>/dev/null) bytes)"
}

# ---------------------------------------------------------------------------
# Updates from the releases of the repository this was built in

UPDATE_TAG="" UPDATE_URL="" UPDATE_SUM=""
find_update() {
	section "Update check"
	UPDATE_TAG="" UPDATE_URL="" UPDATE_SUM=""
	if [[ -n "${LEONUESEN_NO_UPDATE:-}" ]]; then log "off (LEONUESEN_NO_UPDATE)"; return 1; fi
	if [[ -z "${APPIMAGE:-}" ]]; then log "not running as an AppImage; skipped"; return 1; fi
	have curl || { log "curl missing; skipped"; return 1; }
	local json code
	json="$(mktemp)"
	# The newest release (test builds are published as plain releases).
	code="$(curl -sS -m 15 -o "$json" -w '%{http_code}' -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$REPO/releases/latest" 2>&9)"
	if [[ "$code" != 200 ]]; then
		log "no public release reachable (HTTP $code)"
		rm -f "$json"
		return 1
	fi
	local tag url sum
	tag="$(grep -m1 '"tag_name"' "$json" | sed -E 's/.*"tag_name": *"([^"]+)".*/\1/')"
	url="$(grep -o "\"browser_download_url\": *\"[^\"]*/$ASSET\"" "$json" | sed -E 's/.*"(https[^"]+)"/\1/')"
	sum="$(grep -o "\"browser_download_url\": *\"[^\"]*/$ASSET.sha256\"" "$json" | sed -E 's/.*"(https[^"]+)"/\1/')"
	rm -f "$json"
	log "installed: $(version_label "$VERSION"), latest release: $(version_label "$tag")"
	if ! version_newer "$VERSION" "$tag"; then log "up to date"; return 1; fi
	if [[ -z "$url" || -z "$sum" ]]; then log "release $tag has no $ASSET with checksum; skipped"; return 1; fi
	UPDATE_TAG="$tag" UPDATE_URL="$url" UPDATE_SUM="$sum"
	log "update available: $(version_label "$tag")"
}

check_update() {
	find_update || return 0
	ui_yesno "Update verfügbar: $(version_label "$UPDATE_TAG") (installiert: $(version_label "$VERSION")).\nJetzt aktualisieren? Einstellungen, Spielstände, Shader und Logs bleiben erhalten.\n\nUpdate available. Update now?" || return 0
	do_update "$UPDATE_TAG" "$UPDATE_URL" "$UPDATE_SUM"
}

mmss() { printf '%d:%02d' $(($1 / 60)) $(($1 % 60)); }

do_update() {
	local tag="$1" url="$2" sum="$3" dest="${APPIMAGE}" t0=$SECONDS rc=0
	section "Update to $tag"
	local tmp="$dest.download"
	log "\$ curl -fL --retry 3 -o $tmp $url"
	curl -fL --retry 3 -o "$tmp" "$url" 2>&9 || rc=$?
	log "download: exit code $rc, $(stat -c %s "$tmp" 2>/dev/null || echo 0) bytes in $(mmss $((SECONDS - t0))) min"
	((rc == 0)) || { rm -f "$tmp"; die "Download fehlgeschlagen / download failed"; }
	local want got
	want="$(curl -fsSL "$sum" | awk '{print $1}')"
	got="$(sha256sum "$tmp" | awk '{print $1}')"
	log "sha256 expected $want, got $got"
	if [[ -z "$want" || "$want" != "$got" ]]; then rm -f "$tmp"; die "Prüfsumme stimmt nicht, Update verworfen / checksum mismatch, update discarded"; fi
	chmod +x "$tmp"
	mv -f "$tmp" "$dest" || die "Konnte $dest nicht ersetzen / could not replace $dest"
	log "updated; restarting as started: $dest ${MAIN_ARGS[*]:-}"
	publish_log
	exec "$dest" "${MAIN_ARGS[@]}"
}

# ---------------------------------------------------------------------------
# Report: master logs and the last run's folder in one archive.

report() {
	local out="$HOME/leonuesen-x2-report-$(date +%Y%m%d-%H%M%S).tar.gz" run
	local -a files=("$LOG_DIR"/master-*.log "$CONF")
	run="$(ls -1dt "$LOG_DIR"/run-2* 2>/dev/null | head -1)"
	[[ -n "$run" ]] && files+=("$run")
	tar -czf "$out" --ignore-failed-read --exclude='*.png' "${files[@]}" 2>/dev/null
	log "report written: $out"
	ui_info "Bericht gespeichert / report saved:\n$out"
}

# ---------------------------------------------------------------------------
# The title's own graphics settings (its settings.xml in the data folder,
# written by the title itself), as Leonuesen Dark sets them:
# LEONUESEN_GRAPHICS=maximal (default) fewer objects and less grass at a
# distance, no motion blur, particle shadows or screen-space water
# reflections, smaller water reflections; =performance a little less;
# =game puts back the values the title had before. Every draw costs the
# renderer processor time, so fewer objects are more frames. The values
# first found are kept beside the file (settings.xml.leonuesen) and only
# those keys are touched; the change takes effect at the next start.

graphics_preset() {
	local want="${LEONUESEN_GRAPHICS:-maximal}" file
	have python3 || { log "graphics preset: python3 is not installed; the title's settings stay as they are"; return 0; }
	file="$(find "$SAVES" -maxdepth 10 -type f -iname settings.xml 2>/dev/null | while read -r f; do grep -q 'lodScale' "$f" 2>/dev/null && echo "$f"; done | head -n 1)"
	if [[ -z "$file" ]]; then
		log "graphics preset: the title has not written its settings yet (settings.xml under $SAVES); $want applies from the next start"
		return 0
	fi
	python3 -I - "$file" "$want" <<'PY' 2>&1 | while IFS= read -r line; do log "graphics preset: $line"; done
import json, os, re, sys
path, want = sys.argv[1], sys.argv[2]
low = {
    "motionBlur": "false", "motionBlurScale": "0.000000", "motionBlurLimit": "0.000000",
    "rtDynamicShadows": "false", "shadowParticleShadows": "false",
    "waterReflectionResX": "256", "waterReflectionResY": "128", "waterReflectionSSR": "false",
    "grassLod": "0.500000", "lodScale": "0.750000",
    "smallCullThreshold": "1.500000",
    "anisotropicFiltering": "8",
    "maxTexUpgradesPerFrame": "10",
}
if want == "maximal":
    low.update({"lodScale": "0.500000", "grassLod": "0.200000", "smallCullThreshold": "2.500000",
                "decorationResolutionShift": "2"})
effects = re.compile(r"(bloom|depthOfField|dof|chromaticAberration|filmGrain|lensDirt|lightShafts|godRays|sunShafts)", re.I)
side = path + ".leonuesen"
text = open(path, encoding="utf-8", errors="surrogateescape").read()
try:
    kept = json.load(open(side))
except Exception:
    kept = {}
def value(key):
    m = re.search(r"<%s\b[^>]*\bvalue=\"([^\"]*)\"" % key, text)
    return m.group(1) if m else None
def put(key, v):
    global text
    text = re.sub(r"(<%s\b[^>]*\bvalue=\")([^\"]*)(\")" % key, lambda m: m.group(1) + v + m.group(3), text, count=1)
changed = []
if want in ("performance", "maximal"):
    for key in [k for k in kept if k not in low and not effects.search(k)]:
        now = value(key)
        if now is not None and now != kept[key]:
            put(key, kept[key])
            changed.append("%s %s->%s (as before)" % (key, now, kept[key]))
        del kept[key]
    for key in sorted(set(re.findall(r"<([A-Za-z_][A-Za-z0-9_]*)\b[^>]*\bvalue=\"true\"", text))):
        if effects.search(key):
            low[key] = "false"
    for key, v in low.items():
        now = value(key)
        if now is None:
            continue
        if key not in kept:
            kept[key] = now
        if now != v:
            put(key, v)
            changed.append("%s %s->%s" % (key, now, v))
    json.dump(kept, open(side, "w"))
elif kept:
    for key, v in kept.items():
        now = value(key)
        if now is not None and now != v:
            put(key, v)
            changed.append("%s %s->%s" % (key, now, v))
    os.remove(side)
if changed:
    tmp = path + ".part"
    open(tmp, "w", encoding="utf-8", errors="surrogateescape").write(text)
    os.replace(tmp, path)
print("%s in %s: %s" % (want, path, ", ".join(changed) if changed else "nothing to change"))
PY
}

# ---------------------------------------------------------------------------
# The run

# MangoHud's overlay (frame rate, frame time, the card's load and memory),
# if its Vulkan layer is installed; LEONUESEN_HUD=0: off. The renderer is a
# Vulkan program on the Linux side, so the layer sees its frames directly.
hud() {
	[[ "${LEONUESEN_HUD:-1}" != 0 ]] || { log "overlay: MangoHud off (LEONUESEN_HUD=0)"; return 0; }
	local layer=""
	for layer in /usr/share/vulkan/implicit_layer.d/*[Mm]ango[Hh]ud*.json \
		/etc/vulkan/implicit_layer.d/*[Mm]ango[Hh]ud*.json \
		"$HOME"/.local/share/vulkan/implicit_layer.d/*[Mm]ango[Hh]ud*.json; do
		[[ -f "$layer" ]] && break
		layer=""
	done
	if [[ -n "$layer" ]]; then
		export MANGOHUD=1
		export MANGOHUD_CONFIG="${MANGOHUD_CONFIG:-fps,frametime,frame_timing=1,gpu_stats,gpu_core_clock,gpu_temp,gpu_power,vram,cpu_stats,cpu_temp,ram,position=top-left,background_alpha=0.45,round_corners=8,font_size=22}"
		log "overlay: MangoHud ($layer)"
	else
		log "overlay: no MangoHud layer is installed (the frame rate is in this log every 5 s, 'vkback live: ... fps')"
	fi
}

# The shader store's warm step (vk-store warm, as tools/store-warm.sh):
# every shader earlier runs recorded is translated for this build before
# the start. Seconds when nothing is new, minutes after an update; without
# it the run translates what it meets (an overlay shows the progress).
warm() {
	[[ "${LEONUESEN_WARM:-1}" != 0 ]] || { log "warm step skipped (LEONUESEN_WARM=0)"; return 0; }
	section "Shader warm step"
	local t
	t="$(mktemp -d)"
	logged nice -n 10 "$BIN/vk-store" warm "$t/vk" || log "warm step failed (exit code above); the run translates on its own"
	rm -rf "$t"
}

# The switches every run needs, with absolute paths (the title runs from
# another working folder): as tools/play.sh sets them, with the run's
# files in a folder of its own under the logs.
renderer_env() {
	export VICTORY_UMEM_SO="$LIB/libvkback_unix.so"
	export VKB_TRANSLATE_DIR="$BIN/translate-dir"
	export VKB_DXIL_PROBE="$BIN/dxil-probe"
	export VKB_SHADER_STORE="$STORE"
	export VICTORY_SHADER_LOOP_LIMIT="${VICTORY_SHADER_LOOP_LIMIT:-4096}"
	export VICTORY_BCPACK_TABLES
	VICTORY_BCPACK_TABLES="$(winpath "$HERE/share/bcpack-tables.bin")"
	export VICTORY_GAME_DIR VICTORY_CACHE_DIR VICTORY_DATA_DIR VICTORY_LOG
	VICTORY_GAME_DIR="$(winpath "$GAME_DIR")"
	VICTORY_CACHE_DIR="$(winpath "$CACHE")"
	VICTORY_DATA_DIR="$(winpath "$SAVES")"
	if [[ -n "${LEONUESEN_DEBUG:-}" ]]; then VICTORY_LOG="${VICTORY_LOG:-debug}"; else VICTORY_LOG="${VICTORY_LOG:-info}"; fi
	export NO_COLOR=1
}

run_title() {
	section "Start"
	RUN="$LOG_DIR/run-$(date +%Y%m%d-%H%M%S)"
	mkdir -p "$RUN"
	echo "$VERSION" >"$RUN/build.txt"
	export VKB_LIVE_DIR="$RUN/vk" VKB_LIVE_LOG="$RUN/vk.log" VKB_LIVE_SHOT="$RUN/shot"
	export VKB_STATS=1
	[[ "${LEONUESEN_LAT:-0}" == 1 ]] && export VKB_LAT="$RUN/lat.txt"
	# What the title is told about the display: a television of 1920x1080
	# (as a console on a 1080p set), so that it renders for that size and
	# not for 3840x2160; LEONUESEN_DISPLAY=4k as the upstream runs.
	if [[ "${LEONUESEN_DISPLAY:-1080p}" == 4k ]]; then
		unset VICTORY_DISPLAY_MODE
	else
		export VICTORY_DISPLAY_MODE="${VICTORY_DISPLAY_MODE:-1920x1080}"
	fi
	if [[ -z "${LEONUESEN_FULLSCREEN:-}" ]]; then
		export VICTORY_WINDOW_MAX="${VICTORY_WINDOW_MAX:-1600x900}"
	fi
	log "display: the title is told ${VICTORY_DISPLAY_MODE:-3840x2160} (LEONUESEN_DISPLAY=4k: 3840x2160), a window of at most ${VICTORY_WINDOW_MAX:-the screen} (LEONUESEN_FULLSCREEN=1: the screen)"
	log "run folder: $RUN (vk.log: the renderer's log, streamed below with 'vk|'; F9 in the game window marks a moment and saves a screenshot there)"
	hud
	local mem swap
	mem=$(awk '/MemTotal/{print int($2 / 1048576 + 0.5)}' /proc/meminfo)
	swap=$(awk '/SwapTotal/{print int($2 / 1048576 + 0.5)}' /proc/meminfo)
	log "memory: ${mem} GiB RAM + ${swap} GiB swap (title memory on the upstream reference system: about 11 GB, 3 GB of it in VRAM)"
	local v
	for v in VICTORY_UMEM_SO VKB_TRANSLATE_DIR VKB_DXIL_PROBE VKB_SHADER_STORE VICTORY_BCPACK_TABLES VICTORY_GAME_DIR VICTORY_CACHE_DIR VICTORY_DATA_DIR VICTORY_LOG VICTORY_SHADER_LOOP_LIMIT; do
		log "$v=${!v}"
	done
	: >"$RUN/vk.log"
	tail -n +1 -F "$RUN/vk.log" 2>/dev/null > >(while IFS= read -r line; do printf '[%s] vk| %s\n' "$(date +%H:%M:%S)" "$line"; done | tee -a /dev/fd/9 >&2) &
	local streamer=$! rc t0=$SECONDS
	logged "$PROTON_DIR/files/bin/wine" "$BIN/victory.exe" run "$(winpath "$TITLE_EXE")" --execute
	rc=$?
	"$PROTON_DIR/files/bin/wineserver" -k 2>/dev/null || true
	sleep 1
	kill "$streamer" 2>/dev/null
	wait "$streamer" 2>/dev/null
	section "Ended with exit code $rc after $(mmss $((SECONDS - t0))) min"
	log "frame rate (renderer, every 5 s): $(fps_summary "$RUN/vk.log")"
	log "run folder: $RUN"
	return "$rc"
}

play() {
	graphics_preset
	renderer_env
	warm
	run_title
}

# ---------------------------------------------------------------------------

main() {
	MAIN_ARGS=("$@")
	case "${1:-}" in
	--version) echo "$APP $(version_label "$VERSION")"; exit 0 ;;
	--help | -h) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
	--log) ${PAGER:-less} "$LOG_DIR/master-latest.log"; exit 0 ;;
	esac
	system_report
	take_over_dark
	case "${1:-}" in
	--update) check_update ;;
	--report) report ;;
	--setup) setup_proton force; setup_game force ;;
	--run) setup_proton; setup_game; play ;;
	"")
		check_update
		setup_proton
		setup_game
		play
		;;
	*) die "unknown option: $1 (see --help)" ;;
	esac
	log "master log: $LOG"
	publish_log
}

main "$@"
