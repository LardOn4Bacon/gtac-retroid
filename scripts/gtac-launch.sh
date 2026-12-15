#!/usr/bin/env bash
# gtac-launch.sh - start GTA Connected (GTA IV) under Proton 11.0 ARM64 on Armada OS.
# usage: gtac-launch.sh [Launcher.exe args, e.g. /iv /connect host:port]
# Game Mode runs directly in Steam's gamescope (no nesting); resolution is pinned via commandline.txt.
# Desktop mode: re-exec under gamescope (the game stalls on its first frames on KDE's XWayland path).
# Safe to re-run: stops a stale session of this prefix first. Log: ~/.local/state/gtac-retroid/launch-*.log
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

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  return 0
fi

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/gtac-retroid"
SELF=$(readlink -f "$0")
mkdir -p "$STATE"

if [ "${GTAC_INNER:-0}" != "1" ]; then
  LOG="$STATE/launch-$(date +%Y%m%dT%H%M%S).log"
  if [ -d "$STATE" ]; then
    mapfile -t _old_logs < <(find "$STATE" -maxdepth 1 -type f -name 'launch-*.log' -printf '%T@\t%p\n' | sort -nr | cut -f2-)
    if [ "${#_old_logs[@]}" -gt 10 ]; then
      rm -f -- "${_old_logs[@]:10}"
    fi
  fi
  exec >>"$LOG" 2>&1
fi
echo "== gtac-launch $(date) args: $*"

PFX=${GTAC_PFX:-/run/media/armada/SR256/steamapps/compatdata/12210}
STEAMROOT=${GTAC_STEAMROOT:-$HOME/.local/share/Steam}
PROTON=${GTAC_PROTON:-$STEAMROOT/steamapps/common/Proton 11.0 (ARM64)}
SLR=${GTAC_SLR:-$STEAMROOT/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point}
LIBRARY=${GTAC_LIBRARY:-/run/media/armada/SR256}
WINESERVER=${GTAC_WINESERVER:-$PROTON/files/bin-arm64/wineserver}
GD=${GTAC_LAUNCHER_DIR:-"$PFX/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"}
GAMESCOPE_W=${GTAC_GAMESCOPE_W:-1920}
GAMESCOPE_H=${GTAC_GAMESCOPE_H:-1080}

for f in "$PROTON/proton" "$SLR" "$GD/Launcher.exe"; do
  if [ ! -e "$f" ]; then
    echo "missing: $f"
    exit 1
  fi
done

if [ "${GTAC_INNER:-0}" != "1" ]; then
  if pgrep -f 'GTAIV.exe|Launcher.exe' >/dev/null 2>&1; then
    echo "stale session found, stopping"
    if [ -x "$WINESERVER" ]; then
      WINEPREFIX="$PFX/pfx" "$WINESERVER" -k 2>/dev/null || true
    fi
    sleep 3
  fi
  if [ -z "${GAMESCOPE_WAYLAND_DISPLAY:-}" ]; then
    echo "desktop mode: wrapping in gamescope"
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
    export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
    export GTAC_INNER=1
    exec gamescope -W "$GAMESCOPE_W" -H "$GAMESCOPE_H" -w "$GAMESCOPE_W" -h "$GAMESCOPE_H" -f -- "$SELF" "$@"
  fi
  echo "game mode: Steam's gamescope is running, not nesting"
fi

ensure_resolution "${GTAC_GAME_DIR:-/run/media/armada/SR256/gtaiv-1080/GTAIV}/commandline.txt"
cd "$GD" || exit 1
export STEAM_COMPAT_DATA_PATH="$PFX"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAMROOT"
export STEAM_COMPAT_LIBRARY_PATHS="$STEAMROOT:$LIBRARY"
export SteamAppId=12210
# Keep Steam's own game id in Game Mode so gamescope focuses this window.
# Forcing 12210 there leaves only the Steam logo. 12210 is the fallback
# when the variable is unset, which is the desktop case.
export SteamGameId="${SteamGameId:-12210}"
echo "SteamGameId=$SteamGameId SteamAppId=$SteamAppId GAMESCOPE_WAYLAND_DISPLAY=${GAMESCOPE_WAYLAND_DISPLAY:-}"
if [ "${GTAC_HUD:-0}" = "1" ]; then
  export DXVK_HUD=fps
fi
# rear buttons: Y (chat) / Enter (send) while the game runs; the previous InputPlumber profile comes back on exit
CTL="$(dirname "$SELF")/gtac-controller.sh"
if [ -x "$CTL" ]; then "$CTL" load "$$"; trap '"$CTL" restore' EXIT; trap 'exit 143' TERM INT HUP; fi
echo "starting: Launcher.exe $*"
"$SLR" --verb=waitforexitandrun -- "$PROTON/proton" waitforexitandrun "$GD/Launcher.exe" "$@"
echo "launcher exit rc=$?"
