#!/usr/bin/env bash
# Shared desktop and Steam Game Mode setup for gtac-launch.sh and gtac-native.sh.
# Sourced, not executed. Logging, gamescope, the Proton environment, and the
# controller profile live here so the two entry scripts stay in step.
# shellcheck shell=bash

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  printf '%s\n' "gtac-session.sh is sourced by gtac-launch.sh and gtac-native.sh" >&2
  exit 1
fi

# kind is the log prefix: launch-*.log or native-*.log under the state dir.
gtac_session_init() {
  local kind=$1
  STATE="${XDG_STATE_HOME:-$HOME/.local/state}/gtac-retroid"
  SELF=$(readlink -f "$0")
  mkdir -p "$STATE"
  if [ "${GTAC_INNER:-0}" != "1" ]; then
    LOG="$STATE/${kind}-$(date +%Y%m%dT%H%M%S).log"
    if [ -d "$STATE" ]; then
      mapfile -t _old_logs < <(find "$STATE" -maxdepth 1 -type f -name "${kind}-*.log" -printf '%T@\t%p\n' | sort -nr | cut -f2-)
      if [ "${#_old_logs[@]}" -gt 10 ]; then
        rm -f -- "${_old_logs[@]:10}"
      fi
    fi
    exec >>"$LOG" 2>&1
  fi
}

# SD-card library root used by the launch scripts when GTAC_LIBRARY is unset.
# The GTAC prefix is this root plus /gtac/prefix, not Steam's compatdata/12210.
gtac_default_library() {
  printf '%s\n' "${GTAC_LIBRARY:-/run/media/armada/SR256}"
}

# Compat-data root. The Wine prefix is the pfx/ subdirectory.
# GTAC_PFX overrides. Otherwise the path is <library>/gtac/prefix.
gtac_prefix_for_library() {
  local lib=$1
  if [ -n "${GTAC_PFX:-}" ]; then
    printf '%s\n' "$GTAC_PFX"
    return 0
  fi
  printf '%s\n' "${lib}/gtac/prefix"
}

gtac_session_defaults() {
  STEAMROOT=${GTAC_STEAMROOT:-$HOME/.local/share/Steam}
  PROTON=${GTAC_PROTON:-$STEAMROOT/steamapps/common/Proton 11.0 (ARM64)}
  SLR=${GTAC_SLR:-$STEAMROOT/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point}
  LIBRARY=$(gtac_default_library)
  PFX=$(gtac_prefix_for_library "$LIBRARY")
  WINESERVER=${GTAC_WINESERVER:-$PROTON/files/bin-arm64/wineserver}
  GD=${GTAC_LAUNCHER_DIR:-"$PFX/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"}
  GAMESCOPE_W=${GTAC_GAMESCOPE_W:-1920}
  GAMESCOPE_H=${GTAC_GAMESCOPE_H:-1080}
}

gtac_session_require() {
  local f
  for f in "$@"; do
    if [ ! -e "$f" ]; then
      echo "missing: $f"
      return 1
    fi
  done
}

# Proton, the Steam Linux Runtime, and Launcher.exe. The native wrapper does not call this.
gtac_session_require_proton() {
  gtac_session_require "$PROTON/proton" "$SLR" "$GD/Launcher.exe"
}

# Outer process only. Desktop mode replaces this process with gamescope and
# re-runs the entry script. Game Mode leaves Steam's gamescope in place.
gtac_session_enter() {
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
}

gtac_session_game_env() {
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
}

# CTL stays global: the EXIT trap runs after this function returns.
gtac_session_controller() {
  CTL="$(dirname "$SELF")/gtac-controller.sh"
  if [ -x "$CTL" ]; then "$CTL" load "$$"; trap '"$CTL" restore' EXIT; trap 'exit 143' TERM INT HUP; fi
}
