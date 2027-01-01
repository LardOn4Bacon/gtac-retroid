#!/usr/bin/env bash
# gtac-launch.sh - start GTA Connected (GTA IV) under Proton 11.0 ARM64 on Armada OS.
# usage: gtac-launch.sh [Launcher.exe args, e.g. /iv /connect host:port]
# Game Mode runs directly in Steam's gamescope (no nesting); resolution is pinned via commandline.txt.
# Desktop mode: re-exec under gamescope (the game stalls on its first frames on KDE's XWayland path).
# Safe to re-run: stops a stale session of this prefix first. Log: ~/.local/state/gtac-retroid/launch-*.log
# Gamescope, the controller profile, and the log live in gtac-session.sh.
#
# Defaults are the 2026-12-14 device paths. Override them with:
#   GTAC_PFX GTAC_STEAMROOT GTAC_PROTON GTAC_SLR GTAC_LIBRARY GTAC_GAME_DIR
#   GTAC_WINESERVER GTAC_LAUNCHER_DIR GTAC_GAMESCOPE_W GTAC_GAMESCOPE_H
# set -e is off so a missing wineserver does not skip the launch.
set -u

ensure_resolution() {
  local cl="$1" f
  [ -d "$(dirname "$cl")" ] || return 0
  touch "$cl"
  for f in "-width 1280" "-height 720"; do
    grep -qxF -- "$f" "$cl" || { [ -s "$cl" ] && [ -n "$(tail -c1 "$cl")" ] && echo >> "$cl"; echo "$f" >> "$cl"; echo "commandline.txt: added $f"; }
  done
}

# shellcheck source=gtac-session.sh
. "$(dirname "${BASH_SOURCE[0]}")/gtac-session.sh"

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  return 0
fi

gtac_session_init launch
echo "== gtac-launch $(date) args: $*"
gtac_session_defaults
gtac_session_require_proton || exit 1
gtac_session_enter "$@"

ensure_resolution "${GTAC_GAME_DIR:-/run/media/armada/SR256/gtaiv-1080/GTAIV}/commandline.txt"
cd "$GD" || exit 1
gtac_session_game_env
gtac_session_controller
echo "starting: Launcher.exe $*"
"$SLR" --verb=waitforexitandrun -- "$PROTON/proton" waitforexitandrun "$GD/Launcher.exe" "$@"
echo "launcher exit rc=$?"
