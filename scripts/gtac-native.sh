#!/usr/bin/env bash
# gtac-native.sh - start the native RP6 launcher with the same gamescope and
# controller setup as gtac-launch.sh.
# usage: gtac-native.sh [args passed to gtac-rp6-launcher]
#
# Desktop mode re-execs under gamescope. Steam Game Mode already sets
# GAMESCOPE_WAYLAND_DISPLAY, so this script does not nest gamescope and it
# keeps the SteamGameId Steam provided.
#
# gtac-rp6-launcher is a fullscreen SDL program. When a server is joined it
# replaces itself with gtac-launch.sh. Desktop mode leaves GTAC_INNER=1
# exported, so that script does not start a second gamescope. Game Mode does
# not export GTAC_INNER; gtac-launch.sh sees Steam's gamescope and takes its
# game-mode path.
#
# The controller profile is loaded before the UI and restored on exit.
# Log: ~/.local/state/gtac-retroid/native-*.log
# Installed binary: ~/.local/share/gtac-retroid/gtac-rp6-launcher
# Override the binary with GTAC_NATIVE_BIN.
# Device behavior, including Steam Game Mode, is untested.
set -u

# shellcheck source=gtac-session.sh
. "$(dirname "${BASH_SOURCE[0]}")/gtac-session.sh"

if [ "${BASH_SOURCE[0]}" != "$0" ]; then
  return 0
fi

gtac_session_init native
echo "== gtac-native $(date) args: $*"
gtac_session_defaults

if [ -n "${GTAC_NATIVE_BIN:-}" ]; then
  NATIVE=$GTAC_NATIVE_BIN
else
  NATIVE="$(dirname "$SELF")/gtac-rp6-launcher"
fi
if [ ! -e "$NATIVE" ]; then
  echo "missing native launcher: $NATIVE"
  echo "gtac-rp6-launcher is not installed. Run install-v1.sh once a built binary is available."
  exit 1
fi
if [ ! -x "$NATIVE" ]; then
  echo "native launcher is not executable: $NATIVE"
  exit 1
fi

gtac_session_enter "$@"
gtac_session_game_env
gtac_session_controller
echo "starting: gtac-rp6-launcher $*"
"$NATIVE" "$@"
echo "native launcher exit rc=$?"
