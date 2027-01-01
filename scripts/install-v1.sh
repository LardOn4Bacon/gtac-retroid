#!/usr/bin/env bash
# One command for the pieces of the v1 setup that already exist.
#
# Order: preflight, a verified GTA IV 1.0.8.0 exe, the official GTA Connected
# client, the controller profile and launch scripts, Steam shortcuts
# (including "GTA Connected (RP6 Launcher)" -> gtac-native.sh), the Quick Join
# server file, the tuned GTA IV graphics bytes, snow off, a user-visible
# DejaVu Sans, and the native launcher from GTAC_LAUNCHER_BIN, a local
# checkout, or an installed binary.
#
# Preflight only checks. It does not download or replace Proton, FEX, or DXVK.
# Game files come only from the owner's Steam depot, via scripts/fetch-108.sh.
#
# Credits: GTA Connected (Jack's Mini Network), FEX-Emu, Wine, Proton, and
# DXVK. License details are in PLATFORM.md.
#
# --dry-run changes nothing. Untested on device.

set -euo pipefail

script_dir_early=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/gtac-session.sh
source "${script_dir_early}/gtac-session.sh"

dry_run=0
fixture=""
declare -A STEP

usage() {
  cat <<'EOF'
usage: install-v1.sh [--dry-run] [--fixture DIR]

Run the existing setup steps in order. A second run changes nothing.
--dry-run prints what each step would do and writes nothing.
--fixture DIR reads that directory instead of the live Steam install.

The log is ~/.local/state/gtac-retroid/install-v1-<stamp>.log.
GTAC_LAUNCHER_BIN is a built gtac-rp6-launcher executable.
GTAC_LAUNCHER_SRC is a local gtac-rp6-launcher checkout. This script does not clone it.
If the host has no cmake, a source build uses the existing toolbox container gtac-launcher-build.
Untested on device.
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
      --fixture)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-v1.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        fixture=$2
        shift 2
        ;;
      *)
        printf 'install-v1.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${fixture} && ! -d ${fixture} ]]; then
    printf 'install-v1.sh: fixture directory not found: %s\n' "${fixture}" >&2
    exit 2
  fi
}

script_dir() {
  cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd
}

mark() {
  local name=$1
  local status=$2
  STEP[$name]=$status
  printf 'step %s: %s\n' "$name" "$status"
}

word_of() {
  printf '%s\n' "${1%% *}"
}

summary_line() {
  local names=(preflight exe client controller connect shortcuts server settings snow fonts native-launcher)
  local name text
  printf 'summary:'
  for name in "${names[@]}"; do
    text=${STEP[$name]:-skipped}
    printf ' %s=%s' "$name" "$(word_of "$text")"
  done
  printf '\n'
}

skip_from() {
  local reason=$1
  shift
  local name
  for name in "$@"; do
    if [[ ${STEP[$name]:-pending} == pending ]]; then
      mark "$name" "skipped (${reason})"
    fi
  done
}

steam_running() {
  local pid comm
  [[ -d /proc ]] || return 1
  for pid in /proc/[0-9]*; do
    [[ -r ${pid}/comm ]] || continue
    comm=$(cat "${pid}/comm" 2>/dev/null || true)
    case ${comm} in
      steam | steam.sh)
        return 0
        ;;
    esac
  done
  return 1
}

arch_now() {
  if [[ -n ${fixture} && -f ${fixture}/arch ]]; then
    tr -d '[:space:]' <"${fixture}/arch"
    return 0
  fi
  uname -m
}

steam_roots() {
  if [[ -n ${fixture} ]]; then
    if [[ -d ${fixture}/steam-root ]]; then
      printf '%s\n' "${fixture}/steam-root"
    fi
    return 0
  fi
  local home=$1
  local path
  local -a candidates=(
    "${home}/.local/share/Steam"
    "${home}/.steam/steam"
    "${home}/.steam/root"
    "${XDG_DATA_HOME:-${home}/.local/share}/Steam"
  )
  for path in "${candidates[@]}"; do
    [[ -d ${path} ]] || continue
    printf '%s\n' "${path}"
  done
}

libraries() {
  local home=$1
  local py
  py=$(script_dir)/exe_version.py
  if [[ -n ${fixture} && -f ${fixture}/libraryfolders.vdf ]]; then
    python3 "${py}" --list-libraries --substitute "${fixture}" "${fixture}/libraryfolders.vdf"
    return 0
  fi
  local path
  local -a vdfs=(
    "${home}/.local/share/Steam/steamapps/libraryfolders.vdf"
    "${home}/.steam/steam/steamapps/libraryfolders.vdf"
    "${home}/.steam/root/steamapps/libraryfolders.vdf"
  )
  for path in "${vdfs[@]}"; do
    [[ -f ${path} ]] || continue
    python3 "${py}" --list-libraries "${path}"
    return 0
  done
}

find_named_tool() {
  local base=$1
  local home=$2
  local root lib dir
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    dir=${root}/steamapps/common/${base}
    if [[ -e ${dir} ]]; then
      printf '%s\n' "${dir}"
      return 0
    fi
  done < <(steam_roots "${home}")
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    dir=${lib}/steamapps/common/${base}
    if [[ -e ${dir} ]]; then
      printf '%s\n' "${dir}"
      return 0
    fi
  done < <(libraries "${home}")
  return 1
}

exe_is_108() {
  local exe=$1
  local py report
  [[ -f ${exe} ]] || return 1
  py=$(script_dir)/exe_version.py
  report=$(python3 "${py}" --file "${exe}" || true)
  printf '%s\n' "${report}"
  grep -q -F -- 'file version: 1.0.8.0' <<<"${report}"
}

find_verified_exe() {
  local home=$1
  local lib exe
  if [[ -n ${GTAIV_108_DIR:-} ]]; then
    exe=${GTAIV_108_DIR}/GTAIV/GTAIV.exe
    if [[ -f ${exe} ]]; then
      printf '%s\n' "${exe}"
      return 0
    fi
  fi
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    exe=${lib}/gtaiv-1080/GTAIV/GTAIV.exe
    if [[ -f ${exe} ]]; then
      printf '%s\n' "${exe}"
      return 0
    fi
  done < <(libraries "${home}")
  return 1
}

print_depot_steps() {
  local dir
  dir=$(script_dir)
  printf '1.0.8.0 was not found. Owner steps from scripts/fetch-108.sh:\n'
  bash "${dir}/fetch-108.sh" --dry-run || true
}

copy_if_diff() {
  local src=$1
  local target=$2
  local mode=$3
  if [[ -f ${target} ]] && cmp -s "${src}" "${target}"; then
    printf 'unchanged: %s\n' "${target}"
    return 1
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: would install %s -> %s (mode %s)\n' "${src}" "${target}" "${mode}"
    return 0
  fi
  mkdir -p -- "$(dirname -- "${target}")"
  install -m "${mode}" "${src}" "${target}"
  printf 'installed %s\n' "${target}"
  return 0
}

step_preflight() {
  local home=$1
  local arch proton slr gamescope fex dxvk
  arch=$(arch_now)
  printf 'arch: %s\n' "${arch}"
  if [[ ${arch} != aarch64 ]]; then
    mark preflight "skipped (arch is ${arch}, need aarch64)"
    return 1
  fi
  if ! proton=$(find_named_tool "Proton 11.0 (ARM64)" "${home}"); then
    mark preflight "skipped (Proton 11.0 (ARM64) is not installed)"
    return 1
  fi
  if [[ ! -f ${proton}/proton ]]; then
    mark preflight "skipped (Proton 11.0 (ARM64) has no proton script)"
    return 1
  fi
  printf 'proton: %s\n' "${proton}"
  if ! slr=$(find_named_tool "SteamLinuxRuntime_4-arm64" "${home}"); then
    mark preflight "skipped (SteamLinuxRuntime_4-arm64 is not installed)"
    return 1
  fi
  if [[ ! -e ${slr}/_v2-entry-point ]]; then
    mark preflight "skipped (SteamLinuxRuntime_4-arm64 has no _v2-entry-point)"
    return 1
  fi
  printf 'steam linux runtime: %s\n' "${slr}"
  gamescope=$(command -v gamescope || true)
  if [[ -z ${gamescope} ]]; then
    mark preflight "skipped (gamescope is not on PATH)"
    return 1
  fi
  printf 'gamescope: %s\n' "${gamescope}"
  fex=$(command -v FEX || command -v FEXServer || true)
  if [[ -n ${fex} ]]; then
    printf 'fex: %s\n' "${fex}"
  else
    printf 'fex: not found\n'
  fi
  dxvk=$(find "${proton}" -name d3d9.dll -print -quit 2>/dev/null || true)
  if [[ -n ${dxvk} ]]; then
    printf 'dxvk: %s\n' "${dxvk}"
  else
    printf 'dxvk: not found under %s\n' "${proton}"
  fi
  if command -v busctl >/dev/null 2>&1 && busctl --system status org.shadowblip.InputPlumber >/dev/null 2>&1; then
    printf 'inputplumber: reachable\n'
  else
    printf 'inputplumber: not reachable\n'
  fi
  printf 'preflight does not download or replace Proton, FEX, or DXVK\n'
  mark preflight unchanged
}

step_exe() {
  local home=$1
  local exe
  if ! exe=$(find_verified_exe "${home}"); then
    print_depot_steps
    mark exe "skipped (1.0.8.0 not found)"
    return 1
  fi
  if ! exe_is_108 "${exe}"; then
    print_depot_steps
    mark exe "skipped (1.0.8.0 not found)"
    return 1
  fi
  printf 'verified 1.0.8.0: %s\n' "${exe}"
  mark exe unchanged
}

classify_copy_output() {
  local out=$1
  if [[ ${dry_run} -eq 1 ]]; then
    if grep -q -F -- 'dry-run: would install' <<<"${out}"; then
      printf 'unchanged (dry-run: would install files)\n'
    else
      printf 'unchanged\n'
    fi
    return 0
  fi
  if grep -q -E -e '^installed ' <<<"${out}"; then
    printf 'changed\n'
  else
    printf 'unchanged\n'
  fi
}

step_client() {
  local dir prefix
  local -a args=()
  local out rc
  dir=$(script_dir)
  prefix=$(compat_root)
  args+=(--prefix "${prefix}")
  if [[ -n ${fixture} ]]; then
    args+=(--fixture "${fixture}")
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    args+=(--dry-run)
  fi
  set +e
  out=$(bash "${dir}/install-gtac-client.sh" "${args[@]}" 2>&1)
  rc=$?
  set -e
  printf '%s\n' "${out}"
  if [[ ${rc} -ne 0 ]]; then
    mark client "skipped (install-gtac-client.sh exited ${rc})"
    return 1
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    if grep -q -F -- 'dry-run: would download' <<<"${out}"; then
      mark client "unchanged (dry-run: would download the official client)"
    else
      mark client unchanged
    fi
    return 0
  fi
  if grep -q -F -- 'nothing to install' <<<"${out}"; then
    mark client unchanged
  else
    mark client changed
  fi
}

step_controller() {
  local dir dest out rc status
  dir=$(script_dir)
  dest=${XDG_DATA_HOME:-$HOME/.local/share}/gtac-retroid
  local -a args=(--dest "${dest}")
  if [[ ${dry_run} -eq 1 ]]; then
    args+=(--dry-run)
  fi
  set +e
  out=$(bash "${dir}/install-controller.sh" "${args[@]}" 2>&1)
  rc=$?
  set -e
  printf '%s\n' "${out}"
  if [[ ${rc} -ne 0 ]]; then
    mark controller "skipped (install-controller.sh exited ${rc})"
    return 1
  fi
  status=$(classify_copy_output "${out}")
  mark controller "${status}"
}

step_connect() {
  local dir dest out rc
  dir=$(script_dir)
  dest=${XDG_DATA_HOME:-$HOME/.local/share}/gtac-retroid
  set +e
  out=$(copy_if_diff "${dir}/gtac-connect.sh" "${dest}/gtac-connect.sh" 0755 2>&1)
  rc=$?
  set -e
  printf '%s\n' "${out}"
  if [[ ${rc} -ne 0 && ${rc} -ne 1 ]]; then
    mark connect "skipped (could not install gtac-connect.sh)"
    return 1
  fi
  mark connect "$(classify_copy_output "${out}")"
}

step_shortcuts() {
  local dir dest root out rc
  if steam_running; then
    mark shortcuts "skipped (Steam is running; close it or pass --restart-steam to install-shortcuts.sh)"
    return 0
  fi
  dir=$(script_dir)
  dest=${XDG_DATA_HOME:-$HOME/.local/share}/gtac-retroid
  if [[ -n ${fixture} ]]; then
    root=${fixture}/steam-root
  else
    root=${HOME}/.local/share/Steam
  fi
  local -a args=(--steam-root "${root}" --dest "${dest}")
  if [[ ${dry_run} -eq 1 ]]; then
    args+=(--dry-run)
  fi
  set +e
  out=$(bash "${dir}/install-shortcuts.sh" "${args[@]}" 2>&1)
  rc=$?
  set -e
  printf '%s\n' "${out}"
  if [[ ${rc} -ne 0 ]]; then
    mark shortcuts "skipped (install-shortcuts.sh exited ${rc})"
    return 0
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    mark shortcuts "unchanged (dry-run)"
    return 0
  fi
  if grep -q -F -- '"changed": true' <<<"${out}"; then
    mark shortcuts changed
  elif grep -q -E -e '^installed ' <<<"${out}"; then
    mark shortcuts changed
  else
    mark shortcuts unchanged
  fi
}

step_server() {
  local file dir
  file=${XDG_CONFIG_HOME:-$HOME/.config}/gtac-retroid/server
  if [[ -e ${file} ]]; then
    mark server unchanged
    return 0
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    mark server "unchanged (dry-run: would create the server file)"
    return 0
  fi
  dir=$(dirname -- "${file}")
  mkdir -p -- "${dir}"
  cat >"${file}" <<'EOF'
# GTA Connected server, one host:port line.
# Example (documentation address, not a server this repo contacts):
# 203.0.113.10:22000
EOF
  mark server changed
}

# Tuned graphics bytes from the 2026-12-14 SETTINGS.CFG. Offset 572 is not
# one of them: the live file changed that byte later, and the cause is
# unconfirmed. 0-indexed values: 201=0x01 592=0x06 596=0x04 600=0x06 608=0x00.
TUNED_SETTINGS_SHA=25b36ab149dfb93f9b9516e9fc722ceaf47f2583577c66c8e92f641fe03735a4
SETTINGS_BYTES=1469

session_running() {
  local pid comm
  [[ -d /proc ]] || return 1
  for pid in /proc/[0-9]*; do
    [[ -r ${pid}/comm ]] || continue
    comm=$(cat "${pid}/comm" 2>/dev/null || true)
    case ${comm} in
      GTAIV.exe | wineserver)
        return 0
        ;;
    esac
  done
  return 1
}

# GTAC_PFX is the compat-data root, the same override gtac-launch.sh uses.
# The Wine prefix is the pfx directory inside it. The default is
# <library>/gtac/prefix from scripts/gtac-session.sh, not Steam compatdata.
compat_root() {
  local home lib
  if [[ -n ${GTAC_PFX:-} ]]; then
    printf '%s\n' "${GTAC_PFX}"
    return 0
  fi
  home=${HOME}
  if [[ -n ${GTAC_LIBRARY:-} ]]; then
    gtac_prefix_for_library "${GTAC_LIBRARY}"
    return 0
  fi
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    if [[ -e ${lib}/gtaiv-1080/GTAIV ]]; then
      gtac_prefix_for_library "${lib}"
      return 0
    fi
  done < <(libraries "${home}")
  if [[ -n ${fixture} ]]; then
    gtac_prefix_for_library "${fixture}/steam-root"
    return 0
  fi
  gtac_prefix_for_library "$(gtac_default_library)"
}

settings_asset() {
  local dir
  dir=$(script_dir)
  printf '%s\n' "${dir}/../assets/gtaiv/SETTINGS.CFG"
}

asset_ok() {
  local asset=$1
  local got
  [[ -f ${asset} ]] || return 1
  got=$(sha256sum -- "${asset}")
  got=${got%% *}
  [[ ${got} == "${TUNED_SETTINGS_SHA}" ]]
}

backup_copy() {
  local src=$1
  local dir stamp dest
  dir=${XDG_STATE_HOME:-$HOME/.local/state}/gtac-retroid/backup
  stamp=$(date -u +%Y%m%dT%H%M%S%NZ)
  mkdir -p -- "${dir}"
  dest=${dir}/$(basename -- "${src}")-${stamp}
  cp -p -- "${src}" "${dest}"
  printf 'backup: %s\n' "${dest}"
}

# Read-only. gtac-launch.sh writes -width 1280 and -height 720 at launch.
note_resolution() {
  local game cl
  if [[ -n ${GTAC_GAME_DIR:-} ]]; then
    game=${GTAC_GAME_DIR}
  elif [[ -n ${fixture} ]]; then
    game=${fixture}/steam-root/gtaiv-1080/GTAIV
  else
    game=/run/media/armada/SR256/gtaiv-1080/GTAIV
  fi
  cl=${game}/commandline.txt
  if [[ -f ${cl} ]] && grep -qxF -- '-width 1280' "${cl}" && grep -qxF -- '-height 720' "${cl}"; then
    printf 'commandline.txt: 1280x720 already pinned\n'
    return 0
  fi
  printf 'commandline.txt: 720p pin is applied by gtac-launch.sh at launch\n'
}

# settings-status, settings-apply, snow-status, snow-apply.
# Prints one status token. Does not print registry or settings contents.
prefix_tool() {
  python3 - "$@" <<'PY'
import hashlib
import pathlib
import sys
import time

EXPECTED = "25b36ab149dfb93f9b9516e9fc722ceaf47f2583577c66c8e92f641fe03735a4"
SIZE = 1469
OFFSETS = (201, 592, 596, 600, 608)
# On-disk Wine key. Each backslash is stored twice.
SNOW_HEADER = "[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Mods\\\\Snow]"


def tuned_bytes(asset_path):
    try:
        data = pathlib.Path(asset_path).read_bytes()
    except OSError:
        return None
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != SIZE or digest != EXPECTED:
        return None
    return data


def is_snow_header(line):
    if not line.startswith(SNOW_HEADER):
        return False
    rest = line[len(SNOW_HEADER):]
    if rest == "":
        return True
    return rest.startswith(" ") and rest[1:].isdigit()


def enabled_value(line):
    prefix = '"Enabled"=dword:'
    if not line.startswith(prefix):
        return None
    hexpart = line[len(prefix):]
    if hexpart == "" or any(c not in "0123456789abcdefABCDEF" for c in hexpart):
        return None
    return int(hexpart, 16)


def snow_edit(text):
    nl = "\r\n" if "\r\n" in text else "\n"
    had_final = text.endswith("\n")
    lines = text.splitlines()
    header_at = None
    for i, line in enumerate(lines):
        if is_snow_header(line):
            header_at = i
            break
    if header_at is None:
        if lines and lines[-1] == "":
            lines = lines[:-1]
        lines.append(SNOW_HEADER + " " + str(int(time.time())))
        lines.append('"Enabled"=dword:00000000')
        body = nl.join(lines)
        return body + nl
    end = header_at + 1
    value_at = None
    while end < len(lines) and not lines[end].startswith("["):
        if enabled_value(lines[end]) is not None:
            value_at = end
            break
        end += 1
    if value_at is None:
        lines.insert(end, '"Enabled"=dword:00000000')
    else:
        if enabled_value(lines[value_at]) == 0:
            return None
        lines[value_at] = '"Enabled"=dword:00000000'
    body = nl.join(lines)
    if had_final:
        body += nl
    return body


def main():
    cmd = sys.argv[1]
    if cmd in ("settings-status", "settings-apply"):
        cfg = pathlib.Path(sys.argv[2])
        asset = tuned_bytes(sys.argv[3])
        if asset is None:
            print("bad-asset")
            return
        values = {off: asset[off] for off in OFFSETS}
        if not cfg.is_file():
            print("missing")
            return
        cur = cfg.read_bytes()
        if len(cur) != SIZE:
            print("size:%d" % len(cur))
            return
        same = all(cur[off] == values[off] for off in OFFSETS)
        if cmd == "settings-status":
            print("unchanged" if same else "change")
            return
        if same:
            print("unchanged")
            return
        buf = bytearray(cur)
        for off, value in values.items():
            buf[off] = value
        cfg.write_bytes(buf)
        print("change")
        return
    if cmd in ("snow-status", "snow-apply"):
        reg = pathlib.Path(sys.argv[2])
        if not reg.is_file():
            print("missing-file")
            return
        raw = reg.read_bytes()
        if raw.startswith(b"\xff\xfe"):
            text = raw.decode("utf-16le", errors="replace")
            encoding = "utf-16le"
        else:
            text = raw.decode("utf-8", errors="replace")
            encoding = "utf-8"
        edited = snow_edit(text)
        if edited is None:
            print("unchanged")
            return
        if cmd == "snow-status":
            print("change")
            return
        if encoding == "utf-16le":
            reg.write_bytes(edited.encode("utf-16le"))
        else:
            reg.write_bytes(edited.encode("utf-8"))
        print("change")
        return
    print("bad-command")


main()
PY
}

step_settings() {
  local root pfx cfg asset status
  if session_running; then
    mark settings "skipped (game or wineserver is running)"
    return 0
  fi
  root=$(compat_root)
  pfx=${root}/pfx
  if [[ ! -d ${pfx} ]]; then
    mark settings "skipped (prefix not found)"
    return 0
  fi
  note_resolution
  cfg="${pfx}/drive_c/users/steamuser/AppData/Local/Rockstar Games/GTA IV/Settings/SETTINGS.CFG"
  asset=$(settings_asset)
  if ! asset_ok "${asset}"; then
    mark settings "skipped (tuned SETTINGS.CFG asset failed its sha256 check)"
    return 0
  fi
  if [[ ! -f ${cfg} ]]; then
    if [[ ${dry_run} -eq 1 ]]; then
      mark settings "unchanged (dry-run: would install tuned SETTINGS.CFG)"
      return 0
    fi
    status=$(prefix_tool settings-status "${cfg}" "${asset}")
    if [[ ${status} == bad-asset ]]; then
      mark settings "skipped (tuned SETTINGS.CFG asset failed its sha256 check)"
      return 0
    fi
    mkdir -p -- "$(dirname -- "${cfg}")"
    cp -- "${asset}" "${cfg}"
    printf 'settings: installed tuned SETTINGS.CFG\n'
    mark settings changed
    return 0
  fi
  status=$(prefix_tool settings-status "${cfg}" "${asset}")
  case ${status} in
    unchanged)
      mark settings unchanged
      ;;
    bad-asset)
      mark settings "skipped (tuned SETTINGS.CFG asset failed its sha256 check)"
      ;;
    size:*)
      mark settings "skipped (SETTINGS.CFG is ${status#size:} bytes, expected ${SETTINGS_BYTES})"
      ;;
    change)
      if [[ ${dry_run} -eq 1 ]]; then
        mark settings "unchanged (dry-run: would set the tuned graphics bytes)"
        return 0
      fi
      backup_copy "${cfg}"
      status=$(prefix_tool settings-apply "${cfg}" "${asset}")
      if [[ ${status} != change ]]; then
        mark settings "skipped (settings apply returned ${status})"
        return 0
      fi
      printf 'settings: set graphics bytes at offsets 201 592 596 600 608\n'
      mark settings changed
      ;;
    *)
      mark settings "skipped (settings status ${status})"
      ;;
  esac
}

step_snow() {
  local root reg status
  if session_running; then
    mark snow "skipped (game or wineserver is running)"
    return 0
  fi
  root=$(compat_root)
  reg=${root}/pfx/user.reg
  if [[ ! -f ${reg} ]]; then
    mark snow "skipped (user.reg is missing)"
    return 0
  fi
  status=$(prefix_tool snow-status "${reg}")
  case ${status} in
    unchanged)
      mark snow unchanged
      ;;
    change)
      if [[ ${dry_run} -eq 1 ]]; then
        mark snow "unchanged (dry-run: would set Snow Enabled to 0)"
        return 0
      fi
      backup_copy "${reg}"
      status=$(prefix_tool snow-apply "${reg}")
      if [[ ${status} != change ]]; then
        mark snow "skipped (snow apply returned ${status})"
        return 0
      fi
      printf 'snow: set Enabled=dword:00000000\n'
      mark snow changed
      ;;
    *)
      mark snow "skipped (snow status ${status})"
      ;;
  esac
}

user_font_dir() {
  printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/gtac-launcher"
}

# fc-list : family. "DejaVu Sans Mono" does not count.
dejavu_visible() {
  local bin line part
  local -a parts
  if [[ -n ${fixture} ]]; then
    bin=${fixture}/bin/fc-list
    [[ -x ${bin} ]] || return 1
  elif command -v fc-list >/dev/null 2>&1; then
    bin=fc-list
  else
    return 1
  fi
  while IFS= read -r line; do
    IFS=',' read -ra parts <<<"${line}"
    for part in "${parts[@]}"; do
      part=${part#"${part%%[![:space:]]*}"}
      part=${part%"${part##*[![:space:]]}"}
      if [[ ${part} == "DejaVu Sans" ]]; then
        return 0
      fi
    done
  done < <("${bin}" : family 2>/dev/null || true)
  return 1
}

find_dejavu_ttf() {
  local candidate root
  if [[ -n ${fixture} ]]; then
    root=${fixture}/fonts
    if [[ -d ${root} ]]; then
      find "${root}" -type f -name DejaVuSans.ttf -print -quit 2>/dev/null || true
    fi
    return 0
  fi
  for candidate in \
    /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
    /usr/share/fonts/dejavu/DejaVuSans.ttf \
    /usr/share/fonts/TTF/DejaVuSans.ttf \
    /usr/share/fonts/truetype/dejavu-sans-fonts/DejaVuSans.ttf
  do
    if [[ -f ${candidate} ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  find /usr/share/fonts /usr/local/share/fonts "${XDG_DATA_HOME:-$HOME/.local/share}/fonts" \
    -type f -name DejaVuSans.ttf -print -quit 2>/dev/null || true
}

run_fc_cache() {
  local dir=$1
  local bin
  if [[ -n ${fixture} ]]; then
    bin=${fixture}/bin/fc-cache
    if [[ -x ${bin} ]]; then
      "${bin}" -f "${dir}"
    fi
    return 0
  fi
  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f "${dir}" >/dev/null 2>&1 || true
  fi
}

step_fonts() {
  local src dest dir
  if dejavu_visible; then
    printf 'fonts: fc-list already shows DejaVu Sans\n'
    mark fonts unchanged
    return 0
  fi
  src=$(find_dejavu_ttf)
  if [[ -z ${src} ]]; then
    mark fonts "skipped (DejaVu Sans was not found; the launcher can use Liberation Sans or Noto Sans CJK)"
    return 0
  fi
  dir=$(user_font_dir)
  dest=${dir}/DejaVuSans.ttf
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'fonts: would copy %s and run fc-cache\n' "${src}"
    mark fonts "unchanged (dry-run: would copy DejaVu Sans into the user font dir and run fc-cache)"
    return 0
  fi
  if [[ ${src} != "${dest}" ]] && { [[ ! -f ${dest} ]] || ! cmp -s "${src}" "${dest}"; }; then
    mkdir -p -- "${dir}"
    cp -- "${src}" "${dest}"
    printf 'fonts: copied %s\n' "${src}"
  else
    printf 'fonts: DejaVu Sans is in %s; refreshing the font cache\n' "${dest}"
  fi
  run_fc_cache "${dir}"
  mark fonts changed
}

launcher_dest() {
  printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/gtac-retroid/gtac-rp6-launcher"
}

# Executable ELF64, little- or big-endian, machine EM_AARCH64 (183).
aarch64_elf() {
  local path=$1
  [[ -f ${path} && -x ${path} ]] || return 1
  python3 - "${path}" <<'PY'
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as handle:
    hdr = handle.read(20)
if len(hdr) < 20 or hdr[:4] != b"\x7fELF" or hdr[4] != 2:
    sys.exit(1)
if hdr[5] == 1:
    machine = struct.unpack_from("<H", hdr, 18)[0]
elif hdr[5] == 2:
    machine = struct.unpack_from(">H", hdr, 18)[0]
else:
    sys.exit(1)
sys.exit(0 if machine == 183 else 1)
PY
}

have_host_cmake() {
  if [[ -n ${fixture} ]]; then
    [[ -x ${fixture}/bin/cmake ]]
    return
  fi
  command -v cmake >/dev/null 2>&1
}

# toolbox list --containers prints a table. A stopped container is still
# listed, with STATUS exited, configured, or created. toolbox run starts
# that container, so dry-run must not call it.
toolbox_build_ready() {
  local bin list line field
  local -a fields
  if [[ -n ${fixture} ]]; then
    bin=${fixture}/bin/toolbox
    [[ -x ${bin} ]] || return 1
  elif command -v toolbox >/dev/null 2>&1; then
    bin=toolbox
  else
    return 1
  fi
  list=$("${bin}" list --containers 2>/dev/null || true)
  while IFS= read -r line; do
    read -ra fields <<<"${line}"
    for field in "${fields[@]}"; do
      if [[ ${field} == gtac-launcher-build ]]; then
        return 0
      fi
    done
  done <<<"${list}"
  return 1
}

run_host_cmake() {
  if [[ -n ${fixture} ]]; then
    "${fixture}/bin/cmake" "$@"
    return
  fi
  cmake "$@"
}

run_toolbox_cmake() {
  local bin
  if [[ -n ${fixture} ]]; then
    bin=${fixture}/bin/toolbox
  else
    bin=toolbox
  fi
  "${bin}" run -c gtac-launcher-build cmake "$@"
}

install_launcher_file() {
  local src=$1
  local dest=$2
  if [[ -f ${dest} ]] && cmp -s "${src}" "${dest}"; then
    printf 'native-launcher: installed binary already matches\n'
    mark native-launcher unchanged
    return 0
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'native-launcher: would install %s\n' "${src}"
    mark native-launcher "unchanged (dry-run: would install gtac-rp6-launcher)"
    return 0
  fi
  if [[ -f ${dest} ]]; then
    backup_copy "${dest}"
  fi
  if copy_if_diff "${src}" "${dest}" 0755; then
    mark native-launcher changed
  else
    mark native-launcher unchanged
  fi
}

install_from_bin() {
  local bin=$1
  local dest=$2
  note_launcher_shortcut
  if [[ ! -e ${bin} ]]; then
    mark native-launcher "skipped (GTAC_LAUNCHER_BIN is missing: ${bin})"
    return 0
  fi
  if ! aarch64_elf "${bin}"; then
    mark native-launcher "skipped (GTAC_LAUNCHER_BIN is not an executable aarch64 ELF: ${bin})"
    return 0
  fi
  install_launcher_file "${bin}" "${dest}"
}

# These two builds were made on the device. Nothing else under the cache is searched.
known_launcher_bins() {
  local cache
  cache=${HOME}/.cache/gtac-retroid-test
  printf '%s\n' \
    "${cache}/launcher-src-pr7/build/gtac-rp6-launcher" \
    "${cache}/launcher-src/build/gtac-rp6-launcher"
}

find_known_launcher() {
  local candidate
  while IFS= read -r candidate; do
    if aarch64_elf "${candidate}"; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done < <(known_launcher_bins)
  return 1
}

launcher_sibling() {
  local repo sibling
  if [[ -n ${fixture} ]]; then
    return 1
  fi
  repo=$(cd "$(script_dir)/.." && pwd)
  sibling=$(cd "${repo}/.." && pwd)/gtac-rp6-launcher
  if [[ -f ${sibling}/CMakeLists.txt ]]; then
    printf '%s\n' "${sibling}"
    return 0
  fi
  return 1
}

note_launcher_shortcut() {
  local script status
  script=${XDG_DATA_HOME:-$HOME/.local/share}/gtac-retroid/gtac-native.sh
  status=${STEP[shortcuts]:-pending}
  if [[ ${status} == skipped* ]]; then
    printf 'native-launcher: Steam shortcut "GTA Connected (RP6 Launcher)" was not written: %s\n' "${status}"
    return 0
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'native-launcher: dry-run: Steam shortcut "GTA Connected (RP6 Launcher)" would run %s\n' "${script}"
    return 0
  fi
  printf 'native-launcher: Steam shortcut "GTA Connected (RP6 Launcher)" runs %s\n' "${script}"
}

build_launcher_src() {
  local src=$1
  local dest=$2
  local build built
  if [[ ! -f ${src}/CMakeLists.txt ]]; then
    mark native-launcher "skipped (${src} has no CMakeLists.txt; set GTAC_LAUNCHER_BIN to a built gtac-rp6-launcher, or GTAC_LAUNCHER_SRC to a local checkout)"
    return 0
  fi
  note_launcher_shortcut
  if ! have_host_cmake && ! toolbox_build_ready; then
    if [[ -f ${dest} ]]; then
      printf 'native-launcher: cmake is not available and toolbox container gtac-launcher-build was not found; kept the installed binary. Set GTAC_LAUNCHER_BIN to replace it.\n'
      mark native-launcher unchanged
    else
      mark native-launcher "skipped (cmake is not available and toolbox container gtac-launcher-build was not found; set GTAC_LAUNCHER_BIN to a built gtac-rp6-launcher)"
    fi
    return 0
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    if have_host_cmake; then
      printf 'native-launcher: would build %s with cmake and install it when the binary differs\n' "${src}"
    else
      printf 'native-launcher: would build %s inside toolbox container gtac-launcher-build and install it when the binary differs\n' "${src}"
    fi
    mark native-launcher "unchanged (dry-run: would build gtac-rp6-launcher and install it if it differs)"
    return 0
  fi
  build=${src}/build
  if have_host_cmake; then
    printf 'native-launcher: building with host cmake\n'
    if ! run_host_cmake -S "${src}" -B "${build}" -DGTAC_BUILD_TESTS=OFF; then
      mark native-launcher "skipped (cmake configure failed)"
      return 0
    fi
    if ! run_host_cmake --build "${build}" --target gtac-rp6-launcher; then
      mark native-launcher "skipped (cmake build failed)"
      return 0
    fi
  else
    printf 'native-launcher: host cmake is missing; building in toolbox container gtac-launcher-build\n'
    if ! run_toolbox_cmake -S "${src}" -B "${build}" -DGTAC_BUILD_TESTS=OFF; then
      mark native-launcher "skipped (toolbox cmake configure failed)"
      return 0
    fi
    if ! run_toolbox_cmake --build "${build}" --target gtac-rp6-launcher; then
      mark native-launcher "skipped (toolbox cmake build failed)"
      return 0
    fi
  fi
  built=${build}/gtac-rp6-launcher
  if [[ ! -f ${built} ]]; then
    mark native-launcher "skipped (build did not produce gtac-rp6-launcher)"
    return 0
  fi
  install_launcher_file "${built}" "${dest}"
}

step_launcher() {
  local src dest known
  dest=$(launcher_dest)
  if [[ -n ${GTAC_LAUNCHER_BIN:-} ]]; then
    install_from_bin "${GTAC_LAUNCHER_BIN}" "${dest}"
    return 0
  fi
  if [[ -n ${GTAC_LAUNCHER_SRC:-} ]]; then
    build_launcher_src "${GTAC_LAUNCHER_SRC}" "${dest}"
    return 0
  fi
  if [[ -f ${dest} ]]; then
    printf 'native-launcher: installed binary kept; no source checkout\n'
    note_launcher_shortcut
    mark native-launcher unchanged
    return 0
  fi
  if known=$(find_known_launcher); then
    printf 'native-launcher: using built binary %s\n' "${known}"
    note_launcher_shortcut
    install_launcher_file "${known}" "${dest}"
    return 0
  fi
  if src=$(launcher_sibling); then
    build_launcher_src "${src}" "${dest}"
    return 0
  fi
  note_launcher_shortcut
  mark native-launcher "skipped (no launcher source or installed binary; set GTAC_LAUNCHER_BIN to a built gtac-rp6-launcher, or GTAC_LAUNCHER_SRC to a local checkout)"
}

run_body() {
  local home dir failed=0
  home=$1
  dir=$(script_dir)
  printf 'gtac-retroid install-v1\n'
  printf 'utc: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'untested on device\n'
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'mode: dry-run\n'
  else
    printf 'mode: install\n'
  fi
  local name
  for name in preflight exe client controller connect shortcuts server settings snow fonts native-launcher; do
    STEP[$name]=pending
  done
  if ! step_preflight "${home}"; then
    failed=1
    skip_from "preflight failed" exe client controller connect shortcuts server settings snow fonts native-launcher
  elif ! step_exe "${home}"; then
    failed=1
    skip_from "1.0.8.0 not found" client controller connect shortcuts server settings snow fonts native-launcher
  else
    if ! step_client "${dir}"; then
      failed=1
      skip_from "client install failed" controller connect shortcuts server settings snow fonts native-launcher
    else
      if ! step_controller; then
        failed=1
        skip_from "controller install failed" connect shortcuts server settings snow fonts native-launcher
      else
        if ! step_connect; then
          failed=1
          skip_from "connect script install failed" shortcuts server settings snow fonts native-launcher
        else
          step_shortcuts || true
          step_server
          step_settings
          step_snow
          step_fonts
          step_launcher
        fi
      fi
    fi
  fi
  summary_line
  return "${failed}"
}

main() {
  local home state_dir stamp log rc
  parse_args "$@"
  if [[ -z ${HOME:-} ]]; then
    printf 'install-v1.sh: HOME is unset\n' >&2
    exit 1
  fi
  home=$HOME
  umask 077
  state_dir=${XDG_STATE_HOME:-${home}/.local/state}/gtac-retroid
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log=${state_dir}/install-v1-${stamp}.log
  if [[ ${dry_run} -eq 1 ]]; then
    run_body "${home}"
    rc=$?
    printf 'install-v1 log: %s\n' "${log}"
    printf 'dry-run: log file was not written\n'
    exit "${rc}"
  fi
  mkdir -p -- "${state_dir}"
  {
    run_body "${home}"
    rc=$?
    printf 'install-v1 log: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  exit "${PIPESTATUS[0]}"
}

main "$@"
