#!/usr/bin/env bash
# Install the GTA IV rear-button profile and the helper that loads it.
#
# Copies:
#   controller/inputplumber/gtac-gta4.yaml
#     -> ~/.local/share/gtac-retroid/controller/gtac-gta4.yaml
#   scripts/gtac-controller.sh
#     -> ~/.local/share/gtac-retroid/gtac-controller.sh (mode 755)
#   scripts/gtac-launch.sh
#     -> ~/.local/share/gtac-retroid/gtac-launch.sh (mode 755)
#   scripts/gtac-session.sh
#     -> ~/.local/share/gtac-retroid/gtac-session.sh (mode 755)
#   scripts/gtac-native.sh
#     -> ~/.local/share/gtac-retroid/gtac-native.sh (mode 755)
#
# gtac-launch.sh and gtac-native.sh source gtac-session.sh from the same
# directory. install-shortcuts.sh also copies those scripts and adds the
# Steam entries. This script installs the launch scripts that load the
# profile. A second run of either script leaves identical files in place.
#
# A missing inputplumber or busctl is a warning. The copy still succeeds.
# --dry-run prints the steps and writes nothing, including the log.
# Log: ~/.local/state/gtac-retroid/install.log

set -euo pipefail

dry_run=0
dest=""

usage() {
  cat <<'EOF'
usage: install-controller.sh [--dry-run] [--dest DIR]

Copy the GTA IV InputPlumber profile, gtac-controller.sh, gtac-session.sh,
gtac-launch.sh, and gtac-native.sh into ~/.local/share/gtac-retroid. A file
is copied only when its content differs. --dry-run writes nothing. Missing
inputplumber or busctl is a warning, not a failure.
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
      --dest)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-controller.sh: --dest needs a directory\n' >&2
          exit 2
        fi
        dest=$2
        shift 2
        ;;
      *)
        printf 'install-controller.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
}

script_dir() {
  cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd
}

say() {
  printf '%s\n' "$1"
  if [[ $dry_run -eq 0 ]]; then
    printf '%s %s\n' "$(date '+%F %T')" "$1" >>"$LOG"
  fi
}

install_file() {
  local src=$1
  local target=$2
  local mode=$3
  if [[ ! -f $src ]]; then
    say "missing source: $src"
    return 1
  fi
  if [[ -f $target ]] && cmp -s "$src" "$target"; then
    say "unchanged: $target"
    return 0
  fi
  if [[ $dry_run -eq 1 ]]; then
    say "dry-run: would install $src -> $target (mode $mode)"
    return 0
  fi
  mkdir -p -- "$(dirname -- "$target")"
  install -m "$mode" "$src" "$target"
  say "installed $target"
}

warn_tools() {
  if [[ ! -x /usr/bin/inputplumber ]]; then
    say "warning: /usr/bin/inputplumber is missing; the profile cannot load until InputPlumber is installed"
  fi
  if ! command -v busctl >/dev/null 2>&1; then
    say "warning: busctl is missing; gtac-controller.sh cannot talk to InputPlumber until it is installed"
  fi
}

main() {
  local home dir log_dir
  parse_args "$@"
  if [[ -z ${HOME:-} ]]; then
    printf 'install-controller.sh: HOME is unset\n' >&2
    exit 1
  fi
  home=$HOME
  if [[ -z $dest ]]; then
    dest=${XDG_DATA_HOME:-$home/.local/share}/gtac-retroid
  fi
  log_dir=${XDG_STATE_HOME:-$home/.local/state}/gtac-retroid
  LOG=$log_dir/install.log
  dir=$(script_dir)
  if [[ $dry_run -eq 0 ]]; then
    mkdir -p -- "$log_dir"
  fi
  say "dest: $dest"
  warn_tools
  install_file "$dir/../controller/inputplumber/gtac-gta4.yaml" "$dest/controller/gtac-gta4.yaml" 0644
  install_file "$dir/gtac-controller.sh" "$dest/gtac-controller.sh" 0755
  install_file "$dir/gtac-session.sh" "$dest/gtac-session.sh" 0755
  install_file "$dir/gtac-launch.sh" "$dest/gtac-launch.sh" 0755
  install_file "$dir/gtac-native.sh" "$dest/gtac-native.sh" 0755
}

main "$@"
