#!/bin/bash
# gtac-controller.sh - load / restore the GTA IV rear-button profile in InputPlumber.
# usage: gtac-controller.sh load [PID]|restore|status|watch PID
#   load     save the active profile path, then load ours. no-op if ours is already active.
#            with PID: also start a watcher (a systemd --user unit, outside the game's process tree)
#            that restores once PID is gone, so a hard kill of the game still puts the old profile back.
#   watch    wait for PID to exit, then restore (used by load).
#   restore  put the saved profile back (default.yaml if none saved). no-op if ours isn't active.
#   status   print device, profile name and path.
# Never fails the game launch: problems are logged and it exits 0.
# Log: ~/.local/state/gtac-retroid/controller.log
set -u
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/gtac-retroid"
LOG="$STATE/controller.log"
SAVED="$STATE/controller.prev-profile"
PROFILE="${GTAC_CONTROLLER_PROFILE:-$HOME/.local/share/gtac-retroid/controller/gtac-gta4.yaml}"
DEFAULT_PROFILE=/usr/share/inputplumber/profiles/default.yaml
BUSCTL="${BUSCTL:-busctl}"
SVC=org.shadowblip.InputPlumber
IFACE=org.shadowblip.Input.CompositeDevice
mkdir -p "$STATE"

log() { echo "$(date '+%F %T') [$1] $2" >>"$LOG"; [ "$1" = status ] && echo "$2"; return 0; }

# busctl prints: s "value"
prop() { $BUSCTL --system get-property "$SVC" "$1" "$IFACE" "$2" 2>/dev/null | sed -E 's/^s "(.*)"$/\1/'; }

# first composite device named "Retroid Pocket 6", else the first composite device
find_dev() {
  local d first=""
  for d in $($BUSCTL --system tree --list "$SVC" 2>/dev/null | grep -E '/CompositeDevice[0-9]+$'); do
    [ -z "$first" ] && first="$d"
    case "$(prop "$d" Name)" in *"Retroid Pocket 6"*) echo "$d"; return 0;; esac
  done
  [ -n "$first" ] && echo "$first"
}

load_path() { $BUSCTL --system call "$SVC" "$1" "$IFACE" LoadProfilePath s "$2" >/dev/null 2>>"$LOG"; }

cmd="${1:-status}"
WPID="${2:-}"

start_watch() {
  [ -n "$WPID" ] && kill -0 "$WPID" 2>/dev/null || return 0
  local self; self="$(readlink -f "$0")"
  if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --quiet --collect --unit="gtac-controller-watch-$WPID" "$self" watch "$WPID" 2>>"$LOG"; then
    log load "restore watcher started for pid $WPID (systemd unit gtac-controller-watch-$WPID)"
  else
    setsid nohup "$self" watch "$WPID" >/dev/null 2>&1 </dev/null &
    log load "restore watcher started for pid $WPID (setsid fallback)"
  fi
}
DEV="$(find_dev)"
if [ -z "$DEV" ]; then
  log "$cmd" "inputplumber composite device not found; rear buttons stay unmapped"
  exit 0
fi
CUR="$(prop "$DEV" ProfilePath)"

case "$cmd" in
  load)
    [ -r "$PROFILE" ] || { log load "profile missing: $PROFILE"; exit 0; }
    if [ "$CUR" = "$PROFILE" ]; then log load "already active on $DEV"; start_watch; exit 0; fi
    printf '%s\n' "${CUR:-$DEFAULT_PROFILE}" >"$SAVED"
    if load_path "$DEV" "$PROFILE" && [ "$(prop "$DEV" ProfilePath)" = "$PROFILE" ]; then
      log load "loaded $PROFILE on $DEV (saved previous: ${CUR:-none})"
      start_watch
    else
      log load "LoadProfilePath failed on $DEV; rear buttons stay as they were"
    fi
    ;;
  restore)
    if [ "$CUR" != "$PROFILE" ]; then
      log restore "ours not active (active: ${CUR:-none}); nothing to do"; rm -f "$SAVED"; exit 0
    fi
    PREV="$(head -n1 "$SAVED" 2>/dev/null)"
    if [ -z "$PREV" ] || [ ! -r "$PREV" ] || [ "$PREV" = "$PROFILE" ]; then PREV="$DEFAULT_PROFILE"; fi
    if load_path "$DEV" "$PREV"; then log restore "restored $PREV on $DEV"; rm -f "$SAVED"
    else log restore "LoadProfilePath $PREV failed on $DEV"; fi
    ;;
  watch)
    [ -n "$WPID" ] || { echo "usage: $0 watch PID" >&2; exit 2; }
    while kill -0 "$WPID" 2>/dev/null; do sleep 2; done
    log watch "pid $WPID gone"
    exec "$0" restore
    ;;
  status)
    log status "device=$DEV name=$(prop "$DEV" ProfileName) path=$CUR"
    ;;
  *) echo "usage: $0 load [PID]|restore|status|watch PID" >&2; exit 2 ;;
esac
exit 0
