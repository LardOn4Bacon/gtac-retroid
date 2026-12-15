#!/usr/bin/env bash
# One command for the pieces of the v1 setup that already exist.
#
# Order: preflight, a verified GTA IV 1.0.8.0 exe, the official GTA Connected
# client, the controller profile and launch scripts, Steam shortcuts, and the
# Quick Join server file. Later pieces (graphics settings, snow, fonts, the
# native launcher) are marked skipped.
#
# Preflight only checks. It does not download or replace Proton, FEX, or DXVK.
# Game files come only from the owner's Steam depot, via scripts/fetch-108.sh.
#
# Credits: GTA Connected (Jack's Mini Network), FEX-Emu, Wine, Proton, and
# DXVK. License details are in PLATFORM.md.
#
# --dry-run changes nothing. Untested on device.

set -euo pipefail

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
  local dir
  local -a args=()
  local out rc
  dir=$(script_dir)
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

step_todos() {
  mark settings "skipped (not implemented)"
  mark snow "skipped (not implemented)"
  mark fonts "skipped (not implemented)"
  mark native-launcher "skipped (not implemented)"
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
          step_todos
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
