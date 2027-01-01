#!/usr/bin/env bash
# Install the GTA Connected launch scripts and three Steam non-Steam shortcuts.
#
# Copies gtac-launch.sh, gtac-connect.sh, gtac-native.sh, and gtac-session.sh
# to ~/.local/share/gtac-retroid/. Adds "GTA Connected", "GTA Connected
# (Quick Join)", and "GTA Connected (RP6 Launcher)" to every numeric Steam
# userdata config/shortcuts.vdf. Existing shortcuts are kept. An exe path
# that is already present is not added again and is not rewritten. The
# shortcuts file is copied aside before it is rewritten.
#
# Steam has to be closed. If it is running, this script stops unless
# --restart-steam is set, in which case it asks Steam to quit, writes the
# file, and starts Steam again.
#
# --dry-run prints the steps and writes nothing.
# Device behavior of the shortcut writer: the launch command itself was
# verified on device 2026-12-14 against a LAN server. Rewriting shortcuts.vdf,
# including the root end marker, has not been re-run there.

set -euo pipefail

dry_run=0
restart_steam=0
steam_root=""
dest=""

usage() {
  cat <<'EOF'
usage: install-shortcuts.sh [--dry-run] [--restart-steam] [--steam-root DIR] [--dest DIR]

Install gtac-launch.sh, gtac-connect.sh, and gtac-native.sh under
~/.local/share/gtac-retroid and add three non-Steam shortcuts for each Steam
user. "GTA Connected (RP6 Launcher)" starts gtac-native.sh. A second run adds
nothing and does not rewrite shortcuts.vdf. --dry-run writes nothing. If
Steam is running, the script stops unless --restart-steam is set.
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --help | -h)
        usage
        exit 0
        ;;
      --dry-run)
        dry_run=1
        shift
        ;;
      --restart-steam)
        restart_steam=1
        shift
        ;;
      --steam-root)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-shortcuts.sh: --steam-root needs a directory\n' >&2
          exit 2
        fi
        steam_root=$2
        shift 2
        ;;
      --dest)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-shortcuts.sh: --dest needs a directory\n' >&2
          exit 2
        fi
        dest=$2
        shift 2
        ;;
      *)
        printf 'install-shortcuts.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
}

running_home() {
  if [[ -n ${HOME:-} ]]; then
    printf '%s\n' "$HOME"
    return 0
  fi
  return 1
}

steam_running() {
  local pid comm
  [[ -d /proc ]] || return 1
  for pid in /proc/[0-9]*; do
    comm=$(cat "$pid/comm" 2>/dev/null || true)
    case $comm in
      steam | steam.sh)
        return 0
        ;;
    esac
  done
  return 1
}

script_dir() {
  cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd
}

copy_script() {
  local src=$1
  local target=$2
  if [[ -f $target ]] && cmp -s "$src" "$target"; then
    printf 'script unchanged: %s\n' "$target"
    return 0
  fi
  if [[ $dry_run -eq 1 ]]; then
    printf 'dry-run: would install %s\n' "$target"
    return 0
  fi
  install -m 0755 "$src" "$target"
  printf 'installed %s\n' "$target"
}

# Armada's default Steam launch options. The device's existing GTA Connected
# entries already use this string. Every shortcut this script adds gets it.
# An exe path that is already present is left alone, including LaunchOptions.
shortcut_options='/usr/libexec/armada/armada-game-launch %command%'

shortcut_json() {
  local launch=$1
  local connect=$2
  local native=$3
  LAUNCH_EXE=$launch CONNECT_EXE=$connect NATIVE_EXE=$native DEST_DIR=$dest \
    SHORTCUT_OPTIONS=$shortcut_options python3 - <<'PY'
import json
import os

dest = os.environ["DEST_DIR"]
options = os.environ["SHORTCUT_OPTIONS"]
print(json.dumps([
    {"exe": os.environ["LAUNCH_EXE"], "name": "GTA Connected", "startdir": dest, "options": options},
    {"exe": os.environ["CONNECT_EXE"], "name": "GTA Connected (Quick Join)", "startdir": dest, "options": options},
    {"exe": os.environ["NATIVE_EXE"], "name": "GTA Connected (RP6 Launcher)", "startdir": dest, "options": options},
]))
PY
}

run_merge() {
  local vdf=$1
  local launch=$2
  local connect=$3
  local native=$4
  local py dry_flag
  py=$(script_dir)/shortcuts_vdf.py
  dry_flag=()
  if [[ $dry_run -eq 1 ]]; then
    dry_flag=(--dry-run)
  fi
  python3 "$py" merge --vdf "$vdf" "${dry_flag[@]}" < <(shortcut_json "$launch" "$connect" "$native")
}

merge_user() {
  local userdir=$1
  local launch=$2
  local connect=$3
  local native=$4
  local base config vdf report
  base=$(basename -- "$userdir")
  case $base in
    '' | *[!0-9]*)
      return 0
      ;;
  esac
  config=$userdir/config
  vdf=$config/shortcuts.vdf
  printf 'userdata: %s\n' "$userdir"
  if [[ $dry_run -eq 0 ]]; then
    mkdir -p "$config"
  else
    printf 'dry-run: would ensure %s\n' "$config"
  fi
  report=$(run_merge "$vdf" "$launch" "$connect" "$native")
  printf '%s\n' "$report"
  if [[ $dry_run -eq 1 ]]; then
    printf 'dry-run: shortcuts file was not written\n'
  fi
  copy_grid "$userdir" "$report"
}

prepare_and_merge() {
  local userdir=$1
  local launch=$2
  local connect=$3
  local native=$4
  local vdf stamp backup changed
  vdf=$userdir/config/shortcuts.vdf
  if [[ -f $vdf && $dry_run -eq 0 ]]; then
    changed=$(dry_run=1 run_merge "$vdf" "$launch" "$connect" "$native")
    if [[ $changed == *'"changed": true'* ]]; then
      stamp=$(date -u +%Y%m%dT%H%M%SZ)
      backup=$vdf.bak-$stamp
      cp -a -- "$vdf" "$backup"
      printf 'backup: %s\n' "$backup"
    fi
  fi
  merge_user "$userdir" "$launch" "$connect" "$native"
}

copy_grid() {
  local userdir=$1
  local report=$2
  local src grid appid slug file suffix
  local plan
  src=${GTAC_GRID:-$(script_dir)/../assets/grid}
  if [[ ! -d $src ]]; then
    printf 'grid art: none\n'
    return 0
  fi
  grid=$userdir/config/grid
  plan=$(mktemp)
  python3 - "$report" <<'PY' >"$plan"
import json, sys
report = json.loads(sys.argv[1])
slugs = {
    "GTA Connected": "gtac",
    "GTA Connected (Quick Join)": "quick",
}
for name, appid in report.get("appids", {}).items():
    slug = slugs.get(name)
    if slug:
        sys.stdout.write("%s\t%s\t%s\n" % (slug, appid, name))
PY
  local copied=0
  while IFS=$'\t' read -r slug appid _name; do
    [[ -n $slug ]] || continue
    for suffix in "" p _hero _logo; do
      for ext in png jpg; do
        file=$src/${slug}${suffix}.${ext}
        if [[ -f $file ]]; then
          copied=1
          if [[ $dry_run -eq 1 ]]; then
            printf 'dry-run: would copy %s to %s/%s%s.%s\n' "$file" "$grid" "$appid" "$suffix" "$ext"
          else
            mkdir -p "$grid"
            install -m 0644 "$file" "$grid/${appid}${suffix}.${ext}"
            printf 'grid: %s\n' "$grid/${appid}${suffix}.${ext}"
          fi
        fi
      done
    done
  done <"$plan"
  rm -f "$plan"
  if [[ $copied -eq 0 ]]; then
    printf 'grid art: none\n'
  fi
}

main() {
  local home dir launch connect native userdir stopped
  parse_args "$@"
  home=$(running_home) || {
    printf 'install-shortcuts.sh: HOME is unset\n' >&2
    exit 1
  }
  if [[ -z $steam_root ]]; then
    steam_root=$home/.local/share/Steam
  fi
  if [[ -z $dest ]]; then
    dest=${XDG_DATA_HOME:-$home/.local/share}/gtac-retroid
  fi
  dir=$(script_dir)
  launch=$dest/gtac-launch.sh
  connect=$dest/gtac-connect.sh
  native=$dest/gtac-native.sh
  printf 'dest: %s\n' "$dest"
  printf 'steam root: %s\n' "$steam_root"
  stopped=0
  if steam_running; then
    if [[ $restart_steam -eq 0 ]]; then
      printf 'Steam is running. Close it, or pass --restart-steam.\n' >&2
      exit 1
    fi
    if [[ $dry_run -eq 1 ]]; then
      printf 'dry-run: would run steam -shutdown\n'
    else
      steam -shutdown || true
      local i
      for ((i = 0; i < 30; i++)); do
        if ! steam_running; then
          break
        fi
        sleep 1
      done
      if steam_running; then
        printf 'Steam is still running\n' >&2
        exit 1
      fi
    fi
    stopped=1
  else
    printf 'Steam is not running\n'
  fi
  if [[ $dry_run -eq 0 ]]; then
    mkdir -p "$dest"
  fi
  copy_script "$dir/gtac-session.sh" "$dest/gtac-session.sh"
  copy_script "$dir/gtac-launch.sh" "$launch"
  copy_script "$dir/gtac-connect.sh" "$connect"
  copy_script "$dir/gtac-native.sh" "$native"
  local found=0
  shopt -s nullglob
  for userdir in "$steam_root"/userdata/*; do
    [[ -d $userdir ]] || continue
    found=1
    prepare_and_merge "$userdir" "$launch" "$connect" "$native"
  done
  shopt -u nullglob
  if [[ $found -eq 0 ]]; then
    printf 'no numeric Steam userdata directory under %s\n' "$steam_root" >&2
    exit 1
  fi
  if [[ $stopped -eq 1 ]]; then
    if [[ $dry_run -eq 1 ]]; then
      printf 'dry-run: would start steam\n'
    else
      steam >/dev/null 2>&1 &
      printf 'started steam\n'
    fi
  fi
}

main "$@"
