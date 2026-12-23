#!/usr/bin/env bash
# Reforged for Linux, test version. Starts the game with your own Steam copy of Supreme Commander: Forged Alliance and,
# only if you say yes, sends us a report after each run. Everything it does is in this file; README.txt explains it.
#
#   ./start-reforged.sh                    play (full screen)
#   ./start-reforged.sh --window           play in a window
#   ./start-reforged.sh --safe-graphics    play with the heavy graphics off
#   ./start-reforged.sh --game "/folder"   use this Forged Alliance folder (remembered)
#   ./start-reforged.sh --reports yes|no   change your answer about sending reports
#   ./start-reforged.sh --show-report      show the last report exactly as it is (or would be) sent
#   ./start-reforged.sh --send             send reports that are still waiting
VERSION="linux-test-1"
URL="${REFORGED_REPORT_URL:-https://reforgedalliance.com/api/v1/reports}"
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
[ -n "$HERE" ] && [ -n "$HOME" ] || { echo "Your home folder is not known (HOME is empty)."; exit 1; }
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/reforged-linux-test"
SET="$DATA/settings"; LOGS="$DATA/logs"; WAIT="$DATA/reports-waiting"; SENT="$DATA/reports-sent"
umask 077
mkdir -p "$SET" "$LOGS" "$WAIT" "$SENT" || { echo "Cannot write to $DATA"; exit 1; }
ulimit -c 0 2>/dev/null

have() { command -v "$1" >/dev/null 2>&1; }
get() { cat "$SET/$1" 2>/dev/null; }
put() { printf '%s\n' "$2" > "$SET/$1"; }
keep_newest() {  # folder, how many: the older files in that one folder of ours go
  ( cd "${1:?}" || exit; ls -t | tail -n "+$(( $2 + 1 ))" | while IFS= read -r f; do rm -f -- "./${f:?}"; done )
}

# --- talking to the player: the terminal when there is one, else a small window ---
UI=none
if [ -n "$REFORGED_UI" ]; then UI="$REFORGED_UI"
elif [ -t 0 ] && [ -t 1 ]; then UI=term
elif [ -n "$DISPLAY$WAYLAND_DISPLAY" ] && have zenity; then UI=zenity
elif [ -n "$DISPLAY$WAYLAND_DISPLAY" ] && have kdialog; then UI=kdialog
fi
say() {
  case $UI in
    zenity) zenity --info --no-markup --title="Reforged (Linux test)" --width=460 --text="$1" 2>/dev/null ;;
    kdialog) kdialog --title "Reforged (Linux test)" --msgbox "$1" 2>/dev/null ;;
    *) printf '\n%s\n' "$1" ;;
  esac
}
yesno() {  # 0 yes, 1 no, 2 not answered
  local a
  case $UI in
    zenity) zenity --question --no-markup --title="Reforged (Linux test)" --width=460 --ok-label=Yes --cancel-label=No --text="$1" 2>/dev/null ;;
    kdialog) kdialog --title "Reforged (Linux test)" --yesno "$1" 2>/dev/null ;;
    term) while :; do printf '\n%s\n[y/n] ' "$1"; read -r a || return 2; case $a in [Yy]*) return 0 ;; [Nn]*) return 1 ;; esac; done ;;
    *) return 2 ;;
  esac
}
ask() {  # one line of text, empty when skipped
  local a
  case $UI in
    zenity) zenity --entry --title="Reforged (Linux test)" --width=460 --text="$1" 2>/dev/null ;;
    kdialog) kdialog --title "Reforged (Linux test)" --inputbox "$1" 2>/dev/null ;;
    term) printf '\n%s\n> ' "$1" >&2; read -r a && printf '%s' "$a" ;;
  esac
}

# --- the player's Forged Alliance ---
good_game() { [ -n "$1" ] && [ -f "$1/gamedata/lua.scd" ] && [ -f "$1/gamedata/units.scd" ] && [ -d "$1/maps" ]; }
steam_libraries() {
  local root
  for root in "$HOME/.steam/steam" "$HOME/.steam/root" "$HOME/.local/share/Steam" "$HOME/.steam/debian-installation" \
              "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam/data/Steam" \
              "$HOME/snap/steam/common/.local/share/Steam"; do
    [ -d "$root/steamapps" ] || continue
    printf '%s\n' "$root"
    [ -f "$root/steamapps/libraryfolders.vdf" ] && sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$root/steamapps/libraryfolders.vdf"
  done
}
find_game() {
  local g lib
  g="$(get game)"; good_game "$g" && { printf '%s' "$g"; return; }
  while IFS= read -r lib; do
    g="$lib/steamapps/common/Supreme Commander Forged Alliance"
    good_game "$g" && { printf '%s' "$g"; return; }
  done < <(steam_libraries)
}

# --- reports ---
rand_id() { local r; r="$(LC_ALL=C tr -dc 'A-Z0-9' < /dev/urandom 2>/dev/null | head -c 8)"; printf 'R-%s-%s' "${r:0:4}" "${r:4:4}"; }
# (your name, your PC's name and your home folder are taken out)
sed_safe() { printf '%s' "$1" | sed 's/[][\\.*^$|]/\\&/g'; }
mask() {
  local h b u n; h="$(sed_safe "$HOME")"; b="$(sed_safe "$(printf '%s' "$HOME" | tr '/' '\\')")"
  u="$(sed_safe "$(id -un 2>/dev/null)")"; n="$(sed_safe "$(uname -n 2>/dev/null)")"
  local -a e=(-e "s|$h|<home>|Ig" -e "s|$b|<home>|Ig")
  [ ${#u} -ge 2 ] && e+=(-e "s|\([/\\\\]\)$u\([/\\\\]\)|\1<user>\2|Ig" -e "s|\b$u@|<user>@|Ig")
  [ ${#n} -ge 3 ] && [ "$n" != localhost ] && e+=(-e "s|\b$n\b|<pc>|Ig")
  sed "${e[@]}"
}
clean() { if have iconv; then iconv -c -f UTF-8 -t UTF-8 2>/dev/null; else LC_ALL=C tr -cd '\11\12\40-\176'; fi | LC_ALL=C tr -d '\000-\010\013-\037\177'; }
json() {  # stdin as one JSON string (sed for the escapes: awks differ in how they read backslashes)
  printf '"'; LC_ALL=C sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e "s/$(printf '\t')/\\\\t/g" | LC_ALL=C awk '{ if (NR > 1) printf "\\n"; printf "%s", $0 }'; printf '"'
}

gpu_facts() {
  local d
  for d in /sys/class/drm/card[0-9] /sys/class/drm/card[0-9][0-9]; do
    [ -r "$d/device/vendor" ] || continue
    echo "card: vendor $(cat "$d/device/vendor") device $(cat "$d/device/device" 2>/dev/null) driver $(basename "$(readlink -f "$d/device/driver" 2>/dev/null)" 2>/dev/null)"
  done
  have lspci && lspci 2>/dev/null | grep -iE 'vga|3d controller|display controller' | sed 's/^/lspci: /'
  [ -r /proc/driver/nvidia/version ] && head -n 1 /proc/driver/nvidia/version
  echo "Vulkan drivers installed: $(ls /usr/share/vulkan/icd.d /etc/vulkan/icd.d /usr/local/share/vulkan/icd.d 2>/dev/null | grep -i json | tr '\n' ' ')"
  have vulkaninfo && timeout 20 vulkaninfo --summary 2>/dev/null | grep -E 'apiVersion|driverVersion|deviceName|driverName|driverInfo|deviceType' | sed 's/^[[:space:]]*/vulkaninfo: /'
}
system_facts() {
  local osr=/etc/os-release; [ -r $osr ] || osr=/usr/lib/os-release
  echo "system: $(. $osr 2>/dev/null; echo "${PRETTY_NAME:-unknown} (${ID:-?} ${VERSION_ID:-?} ${VARIANT_ID:-})")"
  echo "kernel: $(uname -srm)"
  echo "C library: $(getconf GNU_LIBC_VERSION 2>/dev/null || echo unknown)"
  echo "screen system: ${XDG_SESSION_TYPE:-unknown}, desktop ${XDG_CURRENT_DESKTOP:-unknown}, wayland $([ -n "$WAYLAND_DISPLAY" ] && echo yes || echo no), x11 $([ -n "$DISPLAY" ] && echo yes || echo no), gamescope $([ -n "$GAMESCOPE_WAYLAND_DISPLAY$SteamDeck" ] && echo yes || echo no)"
  echo "machine: $(cat /sys/class/dmi/id/sys_vendor 2>/dev/null) $(cat /sys/class/dmi/id/product_name 2>/dev/null)"
  echo "processor: $(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo 2>/dev/null | head -n 1), $(nproc 2>/dev/null) threads"
  echo "memory: $(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%.1f GB, %.1f GB free", t/1048576, a/1048576}' /proc/meminfo 2>/dev/null)"
  echo "sound: $(have pactl && timeout 5 pactl info 2>/dev/null | sed -n 's/^Server Name: //p')"
  echo "language: ${LC_ALL:-${LANG:-unknown}}"
  gpu_facts
}

make_report() {  # code, how it ended, the player's words, exit code, seconds: $DATA/last-report.txt and last-report.json
  local txt="$DATA/last-report.txt" j="$DATA/last-report.json" head keep tick
  REPORT_ID="$(rand_id)"
  tick="$(grep -aoE 'tick [0-9]+' "$LOG" 2>/dev/null | tail -n 1)"
  head="$({
    echo "Reforged for Linux, $VERSION, report $REPORT_ID"
    echo "What happened: ${3:-(nothing written)}"
    echo "How the run ended: $2 (exit $4, ran $5 s, last game ${tick:-tick: none, no game played})"
    echo "Started with: ${ARGS[*]:-(nothing)}"
    echo "Game files: $GAME"
    echo; echo "== This PC"; system_facts
    echo; echo "== Libraries"; LD_LIBRARY_PATH="$HERE/build-ui" ldd "$HERE/build-ui/moho64ui" 2>&1 | grep -iE 'not found|SDL3|libc\.so'
    LD_LIBRARY_PATH="$HERE/build-ui" ldd "$HERE/build-ui/libdxcompiler.so" 2>&1 | grep -i 'not found'
    echo; echo "== Crash, speed, graphics and errors (picked from the log)"
    grep -aE "crash: |moho64ui: speed:|the machine:|render: card:|the picture's device|Safe Graphics|Ray Tracing|no frame for|frames again|the player's note|a report by hand|closed in order|sound: SDL|window: " "$LOG" 2>/dev/null | head -n 220 | cut -c1-900
    grep -aE '^(error|warning):' "$LOG" 2>/dev/null | sort | uniq -c | sort -rn | head -n 80 | cut -c1-500
    echo; echo "== What the program wrote besides its log (the end of it)"; tail -c 12000 "$ERR" 2>/dev/null
  } | clean | mask)"
  for keep in 220000 120000 50000 15000 0; do
    { printf '%s\n' "$head"
      if [ $keep -gt 0 ] && [ -s "$LOG" ]; then
        echo; echo "== The log's start"; head -c 40000 "$LOG" | clean | mask
        echo; echo "== The log's end"; tail -c $keep "$LOG" | clean | mask
      fi; } > "$txt"
    { printf '{"id":"%s","code":"%s","created":"%s","text":' "$REPORT_ID" "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      json < "$txt"
      printf ',"parts":{"kind":"%s","ended":' "$VERSION"; printf '%s\n' "$2" | json
      printf ',"what_happened":'; printf '%s\n' "$3" | clean | mask | json
      printf ',"ui_language":'; printf '%s\n' "${LANG:-}" | clean | json
      printf '}}'; } > "$j"
    [ "$(wc -c < "$j")" -lt 500000 ] && break
  done
}

post() {  # file: 0 taken, 1 try again later, 2 refused for good
  local s out="$DATA/answer"
  if have curl; then s="$(curl -sS -m 40 -o "$out" -w '%{http_code}' -H 'Content-Type: application/json' --data-binary "@$1" "$URL" 2>>"$DATA/send.log")"
  elif have wget; then wget -q -T 40 -t 1 -O "$out" --header='Content-Type: application/json' --post-file="$1" "$URL" 2>>"$DATA/send.log" && s=200 || s=000
  elif have python3; then s="$(python3 -I -c '
import sys, urllib.request, urllib.error
r = urllib.request.Request(sys.argv[2], open(sys.argv[1], "rb").read(), {"Content-Type": "application/json"})
try: print(urllib.request.urlopen(r, timeout=40).status)
except urllib.error.HTTPError as e: print(e.code)
except Exception: print("000")' "$1" "$URL" 2>>"$DATA/send.log")"
  else echo "no curl, wget or python3 to send with" >> "$DATA/send.log"; return 1; fi
  echo "$(date -u +%FT%TZ) $(basename "$1") $s" >> "$DATA/send.log"
  case $s in 200) return 0 ;; 400|413) return 2 ;; *) return 1 ;; esac
}
send_waiting() {
  local f; LEFT=0
  [ "$(get reports)" = yes ] || return 0
  for f in "$WAIT"/R-*.json; do
    [ -f "$f" ] || continue
    post "$f"
    case $? in 0) mv "$f" "$SENT/" ;; 2) mv "$f" "$SENT/$(basename "$f").refused"; REFUSED=1 ;; *) LEFT=1; break ;; esac
  done
  keep_newest "$SENT" 20; keep_newest "$WAIT" 20
}

# --- the options ---
ARGS=("$@"); MODE=--fullscreen; EXTRA=()
while [ $# -gt 0 ]; do
  case $1 in
    --window) MODE=--window ;;
    --game) shift; if good_game "$1"; then put game "$1"; else say "That folder is not Forged Alliance (no gamedata/lua.scd in it): $1"; exit 1; fi ;;
    --reports) shift; case $1 in yes|no) put reports "$1"; echo "Reports: $1"; exit 0 ;; *) echo "yes or no?"; exit 1 ;; esac ;;
    --show-report) cat "$DATA/last-report.txt" 2>/dev/null || echo "There is no report yet."; exit 0 ;;
    --send) send_waiting; echo "Sending reports: $(get reports). Still waiting: $(ls "$WAIT" | wc -l)"; exit 0 ;;
    -h|--help) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) EXTRA+=("$1") ;;
  esac
  shift
done

if [ "$(uname -m)" != x86_64 ]; then say "This test version is for 64-bit Intel and AMD PCs (this one is $(uname -m))."; exit 1; fi
if [ "$(id -u)" = 0 ]; then say "Please start Reforged as yourself, not as root."; exit 1; fi

if [ -z "$(get reports)" ]; then
  yesno "Thank you for testing Reforged on Linux!

May this test version send us a report after each time you play? That is how we find out what works.

A report holds: your Linux version, graphics card and driver, processor and memory, how the game ran (frame rate, errors, crashes), the game's log, and what you type yourself.
Your user name, your PC's name and your home folder are taken out. The server keeps it for 30 days and it is used only to fix problems.

If you say no, the game works the same and nothing is sent. You can change your answer later (README.txt)."
  case $? in 0) put reports yes ;; 1) put reports no ;; esac  # (not answered: nothing is sent, and it asks again next time)
fi
send_waiting

GAME="$(find_game)"
if [ -z "$GAME" ]; then
  T="Supreme Commander: Forged Alliance was not found. Install it in Steam first. If Install is greyed out: right-click the game, Properties, Compatibility, tick 'Force the use of a specific Steam Play compatibility tool'. It never has to be started there.

If it is somewhere else, start with:  ./start-reforged.sh --game \"/the/folder\""
  case $UI in
    zenity) say "$T"; GAME="$(zenity --file-selection --directory --title="Your Supreme Commander Forged Alliance folder" 2>/dev/null)" ;;
    term) GAME="$(ask "$T
Or type its folder here now (Enter to stop):")" ;;
    *) say "$T"; exit 1 ;;
  esac
  good_game "$GAME" || { [ -n "$GAME" ] && say "That folder is not Forged Alliance (no gamedata/lua.scd in it)."; exit 1; }
fi
put game "$GAME"
lua_text() { printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"; }
{ printf 'GameDir = %s\nReforgedDir = %s\n' "$(lua_text "$GAME")" "$(lua_text "$HERE")"; cat "$HERE/init_linux.lua"; } > "$DATA/init.lua"

# --- after a crash: offer the light graphics ---
if [ "$(get last)" = crash ] && [[ " ${EXTRA[*]} " != *" --safe-graphics "* ]]; then
  yesno "The game crashed last time. Start it now with Safe Graphics (the heavy effects off)?" && EXTRA+=(--safe-graphics)
fi

# --- play ---
# (a first start gets a player profile named Commander, so that the menu opens at once; Change Profile makes others)
[ -f "$DATA/Game.prefs" ] || printf 'profile = { current = 1, profiles = { { Name = "Commander" } } }\nversion = { major = 1 }\n' > "$DATA/Game.prefs"
keep_newest "$LOGS" 20
STAMP="$(date +%Y%m%d-%H%M%S)"; LOG="$LOGS/reforged-$STAMP.log"; ERR="$LOGS/reforged-$STAMP.out"
[ "$(get reports)" = yes ] && export REFORGED_SENDS_REPORTS=1
chmod +x "$HERE/build-ui/moho64ui" 2>/dev/null
[ $UI = term ] && echo "Starting Reforged. The first start prepares the graphics and can take some minutes."
[ $MODE = --window ] && EXTRA=(--size "${REFORGED_SIZE:-1280x720}" "${EXTRA[@]}")
put last running; T0=$(date +%s)
LD_LIBRARY_PATH="$HERE/build-ui${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" MOHO64_FIXES_DIR="$HERE/data/fixes-stock" \
  "$HERE/build-ui/moho64ui" --init "$DATA/init.lua" --prefs "$DATA/Game.prefs" --own "$HERE/ui/data" --log "$LOG" $MODE "${EXTRA[@]}" > /dev/null 2> "$ERR"
CODE=$?; SECS=$(( $(date +%s) - T0 ))

# --- how it ended, and the report ---
if grep -aq 'error: crash: ' "$LOG" 2>/dev/null || [ $CODE = 132 ] || [ $CODE = 134 ] || [ $CODE = 135 ] || [ $CODE = 136 ] || [ $CODE = 139 ]; then RF=RF-951; HOW="a crash"; put last crash
elif ! grep -aq "the picture's device" "$LOG" 2>/dev/null; then RF=RF-952; HOW="it did not start"; put last nostart
elif [ $CODE != 0 ] || ! grep -aq 'moho64ui: closed in order' "$LOG"; then RF=RF-953; HOW="closed by force or stopped early"; put last forced
else RF=RF-950; HOW="closed normally"; put last ok; fi

if grep -aq 'render: card: adapter:.*the processor itself (software)' "$LOG" 2>/dev/null; then
  say "No graphics driver: Reforged found no Vulkan driver for your graphics card, so the processor drew everything. That is far too slow to play. Install your card's Vulkan driver (README.txt, \"If it goes wrong\")."
fi

NOTE=""
if [ "$(get reports)" = yes ]; then
  Q="How did it go? One line about anything wrong, or what worked (Enter to skip):"
  [ $RF = RF-950 ] || Q="Reforged ended badly ($HOW). What were you doing? One line helps a lot (Enter to skip):"
  NOTE="$(ask "$Q")"
fi
make_report "$RF" "$HOW" "$NOTE" "$CODE" "$SECS"
# (a run that went well and has no words of yours: three a day are enough, so that the server keeps room for problems)
TODAY="$(date +%Y%m%d)"; read -r DAY WELL <<< "$(get well)"; [ "$DAY" = "$TODAY" ] || WELL=0
if [ $RF = RF-950 ] && [ -z "$NOTE" ] && ! grep -aq "the player's note" "$LOG"; then WELL=$(( ${WELL:-0} + 1 )); put well "$TODAY $WELL"; else WELL=0; fi
if [ "$(get reports)" = yes ] && [ "$WELL" -gt 3 ]; then
  [ $UI = term ] && say "All well: no report sent (you have sent enough of those today, thank you)."
elif [ "$(get reports)" = yes ]; then
  cp "$DATA/last-report.json" "$WAIT/$REPORT_ID.json"
  send_waiting
  M="Thank you! Your report was sent: $REPORT_ID"
  [ -n "$REFUSED" ] && M="The server did not take the report. It is in $DATA/last-report.txt if you want to pass it on."
  [ "$LEFT" = 1 ] && M="The report could not be sent now. It is kept and goes out the next time you start Reforged."
  if [ $UI = term ] || [ $RF != RF-950 ]; then say "$M"; fi
elif [ $RF != RF-950 ]; then
  say "Reforged ended badly ($HOW). Nothing was sent. The report is in $DATA/last-report.txt if you want to pass it on."
fi
exit 0
