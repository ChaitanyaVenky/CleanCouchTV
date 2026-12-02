#!/usr/bin/env bash
# Undo what setup.sh did on a TV:
#   1. If Couch TV was installed: switch the TV's own home screen back on and make it Home again
#      (couchtv/tv-home/tools/undo.sh), then optionally uninstall the Couch TV app.
#   2. Re-enable every app the clean-up disabled, from the record saved before the first change
#      (cleanyourtv/tools/restore.sh).
#
# Usage: ./restore.sh [TV address]     (TV_HOST works too)
set -euo pipefail
export LC_ALL=C

ROOT="$(cd "$(dirname "$0")" && pwd)"
CYT="$ROOT/cleanyourtv"
CTV="$ROOT/couchtv"
die() { printf '\nError: %s\n' "$*" >&2; exit 1; }

TV_HOST="${1:-${TV_HOST:-}}"
if [ -z "$TV_HOST" ]; then read -r -p "  TV IP address: " TV_HOST || true; fi
[ -n "$TV_HOST" ] || die "no TV address given"
case "$TV_HOST" in *[!A-Za-z0-9.:_-]*) die "'$TV_HOST' is not an IP address or host name" ;; esac
export TV_HOST
TV_SLUG="$(printf '%s' "$TV_HOST" | tr -c 'A-Za-z0-9.-' '_')"
STATE="$ROOT/state/$TV_SLUG"
[ -d "$STATE" ] || die "no setup record for $TV_HOST in state/ (use the same address setup.sh used)"

PY="$CYT/tools/venv/bin/python"; [ -x "$PY" ] || PY="$CYT/tools/venv/Scripts/python.exe"
[ -x "$PY" ] || die "no Python environment: run ./setup.sh once first"
native_path() { if [ -d "$1" ]; then (cd "$1" && { pwd -W 2>/dev/null || pwd; }); else
  printf '%s/%s\n' "$(native_path "$(dirname "$1")")" "$(basename "$1")"; fi; }

if [ "$(cat "$STATE/home-choice" 2>/dev/null)" = couchtv ]; then
  echo "Putting the TV's own home screen back (Couch TV undo)"
  if [ -f "$CYT/tools/adbkey/adbkey" ]; then ADB_KEY="$(native_path "$CYT/tools/adbkey/adbkey")"
  else ADB_KEY="$(native_path "$HOME/.android/adbkey")"; fi
  TV_IP="${TV_HOST%%:*}"; ADB_PORT=5555; case "$TV_HOST" in *:*) ADB_PORT="${TV_HOST##*:}" ;; esac
  export ADB_KEY TV_IP ADB_PORT
  (cd "$CTV" && PY="$PY" TV_NAME="$TV_SLUG" sh tv-home/tools/undo.sh) || die "Couch TV undo failed (see above)"
  read -r -p "  Also uninstall the Couch TV app? (y/n) [y]: " a || true
  case "${a:-y}" in
    [Yy]*) "$PY" "$CTV/tv-home/tools/tvadb.py" shell "pm uninstall app.couchtv.launcher" || true ;;
  esac
  echo keep > "$STATE/home-choice"
fi

if [ -f "$STATE/debloat.txt" ] && [ -f "$STATE/debloated" ]; then
  echo "Re-enabling the apps the clean-up disabled"
  (cd "$CYT" && bash tools/restore.sh "$STATE/debloat.txt")
  rm -f "$STATE/debloated"
else
  echo "No clean-up was recorded for $TV_HOST, so there is nothing to re-enable."
fi
echo "Done. The TV is back the way it was before setup.sh."
