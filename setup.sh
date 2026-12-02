#!/usr/bin/env bash
# CleanCouchTV: clean an Android TV / Google TV over Wi-Fi, then choose its home screen.
#
#   Step 1  Connect to the TV over network ADB (no root, no cable).
#   Step 2  Debloat: disable ads, telemetry and preloaded junk with a tested list for your model
#           (CleanYourTV's tools/disable.sh: backup record first, nothing uninstalled, fully undoable).
#   Step 3  Ask: keep the TV's own home screen, or install the Couch TV home screen.
#
# Usage:   ./setup.sh [TV address]            (macOS, Linux, or Git Bash on Windows; see setup.ps1)
# Undo:    ./restore.sh [TV address]
#
# Environment (all optional):
#   TV_HOST          the TV's IP, or IP:port (default port 5555)
#   TV_ADB_BINARY    path to Google's adb, for paired Wireless debugging (cleanyourtv/tools/native-adb.md)
#   COUCHTV_VERSION  Couch TV release tag to install, e.g. v0.13.20 (default: latest)
#   COUCHTV_APK      a couch-tv-home.apk you already have (skips the download)
#   PRIVACY=1        also let Couch TV switch off its list of known tracking apps (couchtv/docs/PRIVACY.md)
set -euo pipefail
export LC_ALL=C

ROOT="$(cd "$(dirname "$0")" && pwd)"
CYT="$ROOT/cleanyourtv"
CTV="$ROOT/couchtv"
HELPER="$ROOT/scripts/helper.py"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
die()  { printf '\nError: %s\n' "$*" >&2; exit 1; }
# A path the Windows Python can open when this runs in Git Bash (C:/...), unchanged elsewhere.
native_path() { if [ -d "$1" ]; then (cd "$1" && { pwd -W 2>/dev/null || pwd; }); else
  printf '%s/%s\n' "$(native_path "$(dirname "$1")")" "$(basename "$1")"; fi; }
ask() {  # ask <prompt> <default> -> REPLY
  local prompt="$1" def="${2:-}"
  if [ -n "$def" ]; then read -r -p "  $prompt [$def]: " REPLY || true; else read -r -p "  $prompt: " REPLY || true; fi
  REPLY="${REPLY:-$def}"
}
confirm() { ask "$1 (y/n)" "${2:-y}"; case "$REPLY" in [Yy]*) return 0 ;; *) return 1 ;; esac; }

# ---------------------------------------------------------------------------------------------------
say "CleanCouchTV setup"
cat <<'EOF'
  Before you start, on the TV:
    Settings > Device Preferences (or System) > About > press OK on "Build" seven times,
    then Developer options > USB debugging ON (and Network/ADB debugging if the TV has it).
  Keep the TV on and on the same Wi-Fi as this computer.
EOF

# --- Python and the virtual environment ------------------------------------------------------------
say "1/5  Preparing Python"
PY_SYS=""
for cand in python3 python "py -3"; do
  if $cand -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    PY_SYS="$cand"; break
  fi
done
[ -n "$PY_SYS" ] || die "Python 3.11 or newer is needed (python.org, or 'brew install python' on macOS)."
VENV="$CYT/tools/venv"
if [ ! -x "$VENV/bin/python" ] && [ ! -x "$VENV/Scripts/python.exe" ]; then
  info "creating $VENV"
  $PY_SYS -m venv "$VENV"
fi
PY="$VENV/bin/python"; [ -x "$PY" ] || PY="$VENV/Scripts/python.exe"
"$PY" -m pip install -q --disable-pip-version-check -r "$ROOT/requirements.txt" \
  || die "could not install the Python packages in requirements.txt"
info "Python ready: $("$PY" --version)"

# Run CleanYourTV's tools from their own folder, exactly as they expect.
cyt_py() { (cd "$CYT" && MSYS_NO_PATHCONV=1 "$PY" -I "$@"); }

# --- Find and connect to the TV --------------------------------------------------------------------
say "2/5  Connecting to the TV"
TV_HOST="${1:-${TV_HOST:-}}"
if [ -z "$TV_HOST" ]; then
  if confirm "Search this Wi-Fi for Android / Google TVs first?" y; then
    "$PY" "$CTV/scripts/find-tvs.py" 6 || info "(search failed; enter the address by hand)"
  fi
  info "The address is also on the TV: Settings > Network & Internet > your network."
  ask "TV IP address (e.g. 192.168.1.50)" ""
  TV_HOST="$REPLY"
fi
[ -n "$TV_HOST" ] || die "no TV address given"
case "$TV_HOST" in *[!A-Za-z0-9.:_-]*) die "'$TV_HOST' is not an IP address or host name" ;; esac
export TV_HOST
TV_IP="${TV_HOST%%:*}"
ADB_PORT=5555; case "$TV_HOST" in *:*) ADB_PORT="${TV_HOST##*:}" ;; esac
TV_SLUG="$(printf '%s' "$TV_HOST" | tr -c 'A-Za-z0-9.-' '_')"
STATE="$ROOT/state/$TV_SLUG"
mkdir -p "$STATE"

info "Connecting to $TV_HOST. If the TV asks \"Allow USB debugging?\", tick Always allow and press OK."
cyt_py tools/tv.py --probe || die "could not reach the TV. Check the address, that USB debugging is on, and accept the prompt on the TV. See cleanyourtv/docs/TROUBLESHOOTING.md."

getprop() { cyt_py tools/tv.py "getprop $1" 2>/dev/null | tr -d '\r' | head -n 1; }
MODEL="$(getprop ro.product.model)"
DEVICE="$(getprop ro.product.device)"
BRAND="$(getprop ro.product.brand)"
[ -n "$BRAND" ] || BRAND="$(getprop ro.product.manufacturer)"
info "TV: $BRAND $MODEL ($DEVICE)"

cyt_py tools/tv.py 'pm list packages' | tr -d '\r' > "$STATE/packages.txt" \
  || die "could not read the TV's package list"
cyt_py tools/tv.py 'cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME' \
  2>/dev/null | tr -d '\r' > "$STATE/homes.txt" || true
info "$(grep -c '^package:' "$STATE/packages.txt" || true) packages installed"

# --- Choose the debloat list -----------------------------------------------------------------------
say "3/5  Removing ads and unnecessary apps"
LIST="$STATE/debloat.txt"
SKIP_DEBLOAT=""
if [ -f "$STATE/debloated" ] && [ -f "$LIST" ]; then
  info "This TV was already cleaned with $LIST."
  if confirm "Run the same list again (safe; re-applies anything a firmware update switched back on)?" y; then
    :
  else
    SKIP_DEBLOAT=1
  fi
else
  PK="$(native_path "$STATE/packages.txt")"; HM="$(native_path "$STATE/homes.txt")"; LN="$(native_path "$LIST")"
  MATCHES=()   # no mapfile: macOS still ships bash 3.2
  while IFS= read -r row; do MATCHES+=("$row"); done < <("$PY" "$HELPER" match "$PK" "$MODEL" "$DEVICE" "$BRAND")
  echo "  Tested lists from people with similar TVs (best match first):"
  i=0
  for row in "${MATCHES[@]+"${MATCHES[@]}"}"; do
    i=$((i + 1)); IFS=$'\t' read -r _ folder title <<<"$row"
    printf '   %2d) %s\n       %s\n' "$i" "$folder" "$title"
  done
  [ "$i" -gt 0 ] || echo "   (no tested list names this model or brand)"
  echo "    s) Suggested list: only the apps on this TV that most tested lists disable"
  echo "    p) My own list (path to a debloat .txt file)"
  echo "    n) Skip the clean-up"
  ask "Choose" "$([ "$i" -gt 0 ] && echo 1 || echo s)"
  case "$REPLY" in
    [0-9]*)
      [ "$REPLY" -ge 1 ] && [ "$REPLY" -le "$i" ] || die "no list number $REPLY"
      IFS=$'\t' read -r _ folder _ <<<"${MATCHES[$((REPLY - 1))]}"
      SRC=("$CYT/examples/$folder"/debloat*.txt)
      if [ "${#SRC[@]}" -gt 1 ]; then
        echo "  That folder has more than one list:"
        for j in "${!SRC[@]}"; do printf '   %2d) %s\n' "$((j + 1))" "$(basename "${SRC[$j]}")"; done
        ask "Which one" 1
        SRC=("${SRC[$((REPLY - 1))]}")
      fi
      [ -f "$CYT/examples/$folder/README.md" ] && info "Notes for this model: cleanyourtv/examples/$folder/README.md"
      N=$("$PY" "$HELPER" prepare "$LN" "$PK" "$HM" "$(native_path "${SRC[0]}")") ;;
    [Ss]*) N=$("$PY" "$HELPER" suggest "$LN" "$PK" "$HM") ;;
    [Pp]*) ask "Path to your list" ""; [ -f "$REPLY" ] || die "cannot read $REPLY"
           N=$("$PY" "$HELPER" prepare "$LN" "$PK" "$HM" "$(native_path "$REPLY")") ;;
    *) SKIP_DEBLOAT=1; N=0 ;;
  esac

  if [ -z "$SKIP_DEBLOAT" ]; then
    [ "$N" -gt 0 ] || { info "Nothing in that list is installed on this TV."; SKIP_DEBLOAT=1; }
  fi
  # Review: the lists come from other owners, and some disable apps they did not use (a streaming app,
  # Chromecast, the voice assistant). Let the user keep anything they use.
  while [ -z "$SKIP_DEBLOAT" ]; do
    echo
    echo "  These apps will be DISABLED (not uninstalled; ./restore.sh brings them all back):"
    "$PY" "$HELPER" show "$LN"
    echo
    info "Home screens and the setup wizard are never disabled. Core Android parts, HDMI input"
    info "drivers and the Settings app are protected by the clean-up tool as well."
    ask "Numbers of apps you USE and want to keep (e.g. 3 12), 'e' to edit the file, Enter to continue" ""
    case "$REPLY" in
      "") break ;;
      [Ee]) "${EDITOR:-${VISUAL:-vi}}" "$LIST" || info "edit the file by hand: $LIST" ;;
      *) # shellcheck disable=SC2086
         "$PY" "$HELPER" drop "$LN" $REPLY ;;
    esac
  done
  if [ -z "$SKIP_DEBLOAT" ] && ! confirm "Disable the apps above now?" y; then
    SKIP_DEBLOAT=1
  fi
fi

if [ -z "$SKIP_DEBLOAT" ]; then
  # disable.sh writes the restore record first, then refuses anything a TV needs to boot, to show a
  # picture on HDMI, or to open Settings, and reads the TV back afterwards.
  (cd "$CYT" && bash tools/disable.sh "$LIST") || {
    echo
    info "The clean-up reported a problem (above). Packages it could not disable stay as they were."
    confirm "Continue to the home screen step anyway?" y || exit 1
  }
  touch "$STATE/debloated"
  info "Clean-up done. Undo at any time with: ./restore.sh $TV_HOST"
else
  info "Clean-up skipped."
fi

# --- Choose the home screen ------------------------------------------------------------------------
say "4/5  Choose your home screen"
cat <<'EOF'
    1) Keep the TV's own home screen (the existing TV OS, now without the ads and clutter)
    2) Install the Couch TV home screen (scenes with a glass clock, your apps in your order,
       Keep watching across apps; the TV's own home stays installed as a fallback)
EOF
ask "Choose 1 or 2" 1
if [ "$REPLY" != 2 ]; then
  echo keep > "$STATE/home-choice"
  say "5/5  Done"
  info "Your TV keeps its own home screen, cleaned up. Press Home on the remote to see it."
  info "Undo the clean-up:   ./restore.sh $TV_HOST"
  info "Security: when you are finished, switch USB/Network debugging off in Developer options."
  exit 0
fi

# --- Install Couch TV ------------------------------------------------------------------------------
say "5/5  Installing Couch TV"
CFG="$CTV/config.json"
if [ ! -f "$CFG" ]; then
  info "A few optional questions for the home screen (Enter skips; change later in couchtv/config.json)."
  ask "Names of the people who watch, comma separated (e.g. Alex, Sam)" ""
  PEOPLE="$REPLY"
  ask "Your two-letter country code, for where shows stream (e.g. US)" "US"
  "$PY" "$HELPER" config "$(native_path "$CFG")" "$TV_IP" "$PEOPLE" "$REPLY"
  info "wrote couchtv/config.json (weather, look and more: couchtv/docs/CONFIG.md)"
fi

APK="${COUCHTV_APK:-}"
if [ -z "$APK" ]; then
  mkdir -p "$CTV/dist"
  if [ -n "${COUCHTV_VERSION:-}" ]; then
    BASE="https://github.com/Seagey/couch-tv/releases/download/$COUCHTV_VERSION"
  else
    BASE="https://github.com/Seagey/couch-tv/releases/latest/download"
  fi
  APK="$CTV/dist/couch-tv-home.apk"
  info "downloading couch-tv-home.apk from the official Couch TV GitHub release"
  curl -fL --retry 3 -o "$APK" "$BASE/couch-tv-home.apk" || die "download failed: $BASE/couch-tv-home.apk"
  curl -fsL --retry 3 -o "$CTV/dist/SHA256SUMS.txt" "$BASE/SHA256SUMS.txt" || die "checksum download failed"
  "$PY" "$HELPER" sha256 "$(native_path "$APK")" "$(native_path "$CTV/dist/SHA256SUMS.txt")" \
    || { rm -f "$APK"; die "the downloaded app did not match the release checksum; nothing was installed"; }
fi
[ -f "$APK" ] || die "no app at $APK"

# Couch TV's tvadb.py reads ADB_KEY; hand it the key tv.py already used, so the TV trusts it and does
# not ask "Allow USB debugging?" a second time.
if [ -f "$CYT/tools/adbkey/adbkey" ]; then ADB_KEY="$(native_path "$CYT/tools/adbkey/adbkey")"
else ADB_KEY="$(native_path "$HOME/.android/adbkey")"; fi
export ADB_KEY TV_IP ADB_PORT
info "Look at what will change first (dry run, changes nothing):"
(cd "$CTV" && PY="$PY" DRY_RUN=1 TV_NAME="$TV_SLUG" sh tv-home/tools/apply.sh) || true
confirm "Install Couch TV and make it the home screen?" y || { info "Stopped. Nothing else was changed."; exit 0; }
(cd "$CTV" && PY="$PY" APK="$(native_path "$APK")" TV_NAME="$TV_SLUG" sh tv-home/tools/apply.sh) \
  || die "Couch TV did not finish installing (see above). It is safe to run ./setup.sh again."
echo couchtv > "$STATE/home-choice"

say "All done"
info "Couch TV is your home screen. The TV's own home stays installed and switched on as a fallback."
info "Change names, weather and look: edit couchtv/config.json, then run ./setup.sh again."
info "Undo everything:  ./restore.sh $TV_HOST"
info "Security: when you are finished, switch USB/Network debugging off in Developer options."
