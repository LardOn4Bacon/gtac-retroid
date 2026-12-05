#!/usr/bin/env bash
# Read-only probe for the Retroid Pocket 6 (Armada OS).
#
# Prints /etc/os-release, uname -m, getconf PAGE_SIZE, the running user's
# passwd entry, XDG_SESSION_TYPE, the current display mode, vulkaninfo
# --summary, whether VK_EXT_map_memory_placed is advertised, InputPlumber's
# target list for device 0, and Proton and FEX paths. The only file this
# process writes is a timestamped log under the running user's home.
#
# set -e is intentionally off. A missing command is recorded and the rest of
# the checks still run. The process exits non-zero when any required command
# or /etc/os-release is missing.
#
# Display mode
# ------------
# wayland-info, with no arguments, reads the Wayland wl_output global and
# does not set a mode. KDE Plasma (KWin) and Gamescope both publish
# wl_output. The active mode is the mode event whose flags include
# "current". KWin sends that event for the current mode only. Gamescope's
# session compositor creates a wl_output for its scanout.
#
# When WAYLAND_DISPLAY is unset (an SSH login that did not import the
# session), sockets are listed first. wayland-info is then run with
# WAYLAND_DISPLAY set to each wayland-* or gamescope-* socket in
# XDG_RUNTIME_DIR, or /run/user/<uid> when that variable is unset. The
# default display, which fails over SSH before any socket is known, is
# queried only when that directory has no such socket.
#
# If wayland-info is not installed, that command is recorded as missing and
# the script still tries, in order:
#   kscreen-doctor -o
#     KDE Plasma. The -o flag only prints. No output mode argument is passed.
#   wlr-randr
#     No arguments, so it only prints. This speaks wlr-output-management.
#     Gamescope does not implement that protocol, so the command can fail
#     in Game Mode.
# If none of those report a mode, connector status and advertised modes are
# read from /sys/class/drm. That list is the modes the kernel advertises,
# not the compositor's selected mode.
#
# Steam
# -----
# Steam login and config files are left unread. The script does not open
# config.vdf, loginusers.vdf, registry.vdf, ssfn* files, or anything under
# userdata/ or config/. Proton and FEX are found by file name on PATH and
# under the usual Steam compatibilitytools.d directories (plus the FEX
# library directories). A sibling file named "version" next to a proton
# launcher is read. The proton program is not executed. `FEX` treats its
# arguments as a guest program, so `FEX --version` is not a version query
# on current FEX (the 2026-12-05 device run exited 248). The version string
# is read with `FEXServer -v` or `FEXGetConfig --version`, which print and
# exit. Extra Steam library folders are not scanned, because locating them
# means reading Steam's library config.
#
# --fixture DIR reads sample command output from that directory instead of
# the live system, so CI can run the script. The log file still goes under
# the real home directory of the account running the script.
#
# Fixture files (omit a required file to simulate a missing command):
#   os-release, uname-m, page-size, user, passwd,
#   session-type (optional; absent means unset),
#   wayland-info,
#   kscreen-doctor, wlr-randr, drm-sysfs (optional fallbacks),
#   vulkaninfo-summary,
#   vulkaninfo-extension (optional "yes", "no", or "unknown"),
#   inputplumber-version (optional), inputplumber-targets,
#   proton-fex-paths (optional; absent means none found).
#
# A device run on 2026-12-05 is saved, with device UUIDs removed, in
# tests/fixtures/probe/device-20261205.log.

# pipefail is on so a failing pipeline is visible in $?.
# set -e is off so one missing command cannot skip later checks.
set -uo pipefail

fixture=""
faults=()
tmp_files=()
last_rc=0

binary_names=(
  proton
  FEX
  FEXBash
  FEXInterpreter
  FEXServer
  FEXRootFSFetcher
  FEXGetConfig
  fex
)

usage() {
  cat <<'EOF'
usage: probe.sh [--fixture DIR]

Read-only probe. Writes $HOME/gtac-retroid-probe-<utc>-<pid>.log and prints
that path last. The running user's passwd entry comes from `id -un` and
`getent passwd`. Device behavior: untested on device.

Display mode is `wayland-info` with no arguments (Wayland wl_output). KDE
Plasma and Gamescope both publish wl_output. The active mode is the one
whose flags include "current". The command does not set a mode.

--fixture DIR   Print sample command output from DIR instead of the live system.
--help          Show this help.
EOF
}

in_fixture() {
  [[ -n ${fixture} ]]
}

note_fault() {
  local msg=$1
  local existing
  if ((${#faults[@]} > 0)); then
    for existing in "${faults[@]}"; do
      [[ ${existing} == "${msg}" ]] && return 0
    done
  fi
  faults+=("${msg}")
  printf '%s\n' "${msg}"
}

note_missing_command() {
  note_fault "missing command: $1"
}

note_missing_file() {
  note_fault "missing file: $1"
}

section() {
  printf '\n===== %s =====\n' "$1"
}

# Invoked from the EXIT trap in the logging pipeline, so ShellCheck cannot
# see a direct call.
# shellcheck disable=SC2317,SC2329
cleanup() {
  local f
  if ((${#tmp_files[@]} > 0)); then
    for f in "${tmp_files[@]}"; do
      rm -f -- "${f}"
    done
  fi
}

is_blocked_path() {
  case $1 in
    */config/* | */userdata/* | */config.vdf | */loginusers.vdf | */registry.vdf | */ssfn* | *.vdf)
      return 0
      ;;
  esac
  return 1
}

is_wanted_name() {
  local name
  for name in "${binary_names[@]}"; do
    [[ $1 == "${name}" ]] && return 0
  done
  return 1
}

# Run an argv that is already known to be the probe's own fixed command.
# stdout is printed in full. stderr is capped so a noisy driver cannot
# swamp the log the owner sends back.
run_existing() {
  local seconds=$1
  shift
  local arg out err err_lines
  printf 'command:'
  for arg in "$@"; do
    printf ' %q' "${arg}"
  done
  printf '\n'
  out=$(mktemp) || {
    printf 'mktemp failed\n'
    last_rc=1
    return 1
  }
  tmp_files+=("${out}")
  err=$(mktemp) || {
    printf 'mktemp failed\n'
    last_rc=1
    return 1
  }
  tmp_files+=("${err}")
  if command -v timeout >/dev/null 2>&1; then
    timeout --foreground "${seconds}" "$@" >"${out}" 2>"${err}"
  else
    "$@" >"${out}" 2>"${err}"
  fi
  last_rc=$?
  cat -- "${out}"
  if [[ -s ${err} ]]; then
    printf -- '--- stderr ---\n'
    head -n 200 -- "${err}"
    err_lines=$(wc -l <"${err}" | tr -d '[:space:]')
    if [[ ${err_lines} -gt 200 ]]; then
      printf '(stderr truncated after 200 lines)\n'
    fi
  fi
  printf 'exit: %s\n' "${last_rc}"
  return 0
}

run_installed() {
  local seconds=$1
  local bin=$2
  shift 2
  if ! command -v "${bin}" >/dev/null 2>&1; then
    note_missing_command "${bin}"
    last_rc=127
    return 1
  fi
  run_existing "${seconds}" "$@"
}

probe_os_release() {
  section "/etc/os-release"
  if in_fixture; then
    if [[ -f ${fixture}/os-release ]]; then
      cat -- "${fixture}/os-release"
    else
      note_missing_file "/etc/os-release"
    fi
    return 0
  fi
  if [[ -r /etc/os-release ]]; then
    cat -- /etc/os-release
  else
    note_missing_file "/etc/os-release"
  fi
}

probe_uname() {
  section "uname -m"
  if in_fixture; then
    if [[ -f ${fixture}/uname-m ]]; then
      cat -- "${fixture}/uname-m"
    else
      note_missing_command uname
    fi
    return 0
  fi
  run_installed 10 uname uname -m || true
}

probe_page_size() {
  section "getconf PAGE_SIZE"
  if in_fixture; then
    if [[ -f ${fixture}/page-size ]]; then
      cat -- "${fixture}/page-size"
    else
      note_missing_command getconf
    fi
    return 0
  fi
  run_installed 10 getconf getconf PAGE_SIZE || true
}

current_user_name() {
  if in_fixture; then
    if [[ -f ${fixture}/user ]]; then
      local line
      IFS= read -r line <"${fixture}/user" || true
      printf '%s\n' "${line}"
      return 0
    fi
    note_missing_command id
    return 1
  fi
  if ! command -v id >/dev/null 2>&1; then
    note_missing_command id
    return 1
  fi
  id -un
}

probe_passwd() {
  local user
  section "getent passwd"
  if ! user=$(current_user_name); then
    printf 'queried:\n'
  else
    printf 'queried: %s\n' "${user}"
  fi
  if in_fixture; then
    if [[ -f ${fixture}/passwd ]]; then
      cat -- "${fixture}/passwd"
    else
      note_missing_command getent
    fi
    return 0
  fi
  if ! command -v getent >/dev/null 2>&1; then
    note_missing_command getent
    return 0
  fi
  if [[ -z ${user:-} ]]; then
    printf 'getent skipped because the user name is empty\n'
    return 0
  fi
  run_existing 10 getent passwd "${user}" || true
}

probe_session_type() {
  section "XDG_SESSION_TYPE"
  if in_fixture; then
    if [[ -f ${fixture}/session-type ]]; then
      local line
      IFS= read -r line <"${fixture}/session-type" || true
      if [[ -n ${line} ]]; then
        printf '%s\n' "${line}"
      else
        printf 'unset\n'
      fi
    else
      printf 'unset\n'
    fi
    return 0
  fi
  if [[ -n ${XDG_SESSION_TYPE:-} ]]; then
    printf '%s\n' "${XDG_SESSION_TYPE}"
  else
    printf 'unset\n'
  fi
}

runtime_dir() {
  if [[ -n ${XDG_RUNTIME_DIR:-} ]]; then
    printf '%s\n' "${XDG_RUNTIME_DIR}"
    return 0
  fi
  if command -v id >/dev/null 2>&1; then
    printf '/run/user/%s\n' "$(id -u)"
  fi
}

# Print socket names (wayland-0, gamescope-0, ...), one per line.
discover_wayland_sockets() {
  local runtime path base had=0
  runtime=$(runtime_dir || true)
  [[ -n ${runtime} && -d ${runtime} ]] || return 0
  shopt -q nullglob && had=1
  shopt -s nullglob
  for path in \
    "${runtime}"/wayland-[0-9] \
    "${runtime}"/wayland-[0-9][0-9] \
    "${runtime}"/gamescope-[0-9] \
    "${runtime}"/gamescope-[0-9][0-9]; do
    [[ -S ${path} ]] || continue
    base=$(basename -- "${path}")
    printf '%s\n' "${base}"
  done
  [[ ${had} -eq 1 ]] || shopt -u nullglob
}

query_wayland_info() {
  local display=$1
  if [[ -n ${display} ]]; then
    printf 'WAYLAND_DISPLAY=%s\n' "${display}"
    if command -v timeout >/dev/null 2>&1; then
      timeout --foreground 20s env WAYLAND_DISPLAY="${display}" wayland-info >"${out_file}" 2>"${err_file}"
    else
      env WAYLAND_DISPLAY="${display}" wayland-info >"${out_file}" 2>"${err_file}"
    fi
  else
    printf 'WAYLAND_DISPLAY=(unset, wayland-info default)\n'
    if command -v timeout >/dev/null 2>&1; then
      timeout --foreground 20s wayland-info >"${out_file}" 2>"${err_file}"
    else
      wayland-info >"${out_file}" 2>"${err_file}"
    fi
  fi
  last_rc=$?
  printf 'command: wayland-info\n'
  cat -- "${out_file}"
  if [[ -s ${err_file} ]]; then
    printf -- '--- stderr ---\n'
    head -n 200 -- "${err_file}"
  fi
  printf 'exit: %s\n' "${last_rc}"
}

out_file=""
err_file=""

prepare_capture_files() {
  out_file=$(mktemp) || return 1
  tmp_files+=("${out_file}")
  err_file=$(mktemp) || return 1
  tmp_files+=("${err_file}")
}

probe_display_live() {
  local display_ok=0 queried=" " name
  printf '%s\n' \
    'method: wayland-info (wl_output, no arguments, read-only). Active mode flags include "current". KDE Plasma Wayland and Gamescope Wayland both publish wl_output. When WAYLAND_DISPLAY is unset, discovered sockets are queried before the default display.'
  if ! command -v wayland-info >/dev/null 2>&1; then
    note_missing_command wayland-info
  elif ! prepare_capture_files; then
    printf 'mktemp failed\n'
  else
    if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
      query_wayland_info "${WAYLAND_DISPLAY}"
      if [[ ${last_rc} -eq 0 ]]; then
        display_ok=1
      fi
    else
      while IFS= read -r name; do
        [[ -n ${name} ]] || continue
        case ${queried} in
          *" ${name} "*) continue ;;
        esac
        queried+="${name} "
        query_wayland_info "${name}"
        if [[ ${last_rc} -eq 0 ]]; then
          display_ok=1
          break
        fi
      done < <(discover_wayland_sockets || true)
      if [[ ${display_ok} -eq 0 && ${queried} == " " ]]; then
        query_wayland_info ""
        if [[ ${last_rc} -eq 0 ]]; then
          display_ok=1
        fi
      fi
    fi
  fi

  if [[ ${display_ok} -eq 0 ]]; then
    printf -- '--- fallback: kscreen-doctor -o (KDE Plasma, print only) ---\n'
    if command -v kscreen-doctor >/dev/null 2>&1; then
      run_existing 20 kscreen-doctor -o || true
      if [[ ${last_rc} -eq 0 ]]; then
        display_ok=1
      fi
    else
      printf 'not installed\n'
    fi
  fi

  if [[ ${display_ok} -eq 0 ]]; then
    printf -- '--- fallback: wlr-randr (no arguments, print only) ---\n'
    if command -v wlr-randr >/dev/null 2>&1; then
      run_existing 20 wlr-randr || true
      if [[ ${last_rc} -eq 0 ]]; then
        display_ok=1
      fi
    else
      printf 'not installed\n'
    fi
  fi

  if [[ ${display_ok} -eq 0 ]]; then
    probe_drm_sysfs
  fi
}

probe_drm_sysfs() {
  local found=0 conn base had=0
  printf -- '--- /sys/class/drm (advertised modes, not the compositor selection) ---\n'
  shopt -q nullglob && had=1
  shopt -s nullglob
  for conn in /sys/class/drm/card*-*; do
    [[ -f ${conn}/status ]] || continue
    found=1
    base=$(basename -- "${conn}")
    printf 'connector: %s\n' "${base}"
    printf 'status: %s\n' "$(tr -d '\n' <"${conn}/status")"
    if [[ -f ${conn}/enabled ]]; then
      printf 'enabled: %s\n' "$(tr -d '\n' <"${conn}/enabled")"
    fi
    if [[ -f ${conn}/modes ]]; then
      printf 'modes:\n'
      head -n 20 -- "${conn}/modes"
    fi
  done
  [[ ${had} -eq 1 ]] || shopt -u nullglob
  if [[ ${found} -eq 0 ]]; then
    printf 'no DRM connectors in /sys/class/drm\n'
  fi
}

probe_display() {
  section "display mode"
  if in_fixture; then
    printf '%s\n' \
      'method: wayland-info (wl_output, no arguments, read-only). Active mode flags include "current". KDE Plasma Wayland and Gamescope Wayland both publish wl_output. When WAYLAND_DISPLAY is unset, discovered sockets are queried before the default display.'
    if [[ -f ${fixture}/wayland-sockets ]]; then
      local socket_name
      while IFS= read -r socket_name || [[ -n ${socket_name} ]]; do
        [[ -n ${socket_name} ]] || continue
        printf 'WAYLAND_DISPLAY=%s\n' "${socket_name}"
      done <"${fixture}/wayland-sockets"
    fi
    if [[ -f ${fixture}/wayland-info ]]; then
      printf -- '--- wayland-info ---\n'
      cat -- "${fixture}/wayland-info"
      return 0
    fi
    note_missing_command wayland-info
    if [[ -f ${fixture}/kscreen-doctor ]]; then
      printf -- '--- fallback: kscreen-doctor -o ---\n'
      cat -- "${fixture}/kscreen-doctor"
    fi
    if [[ -f ${fixture}/wlr-randr ]]; then
      printf -- '--- fallback: wlr-randr ---\n'
      cat -- "${fixture}/wlr-randr"
    fi
    if [[ -f ${fixture}/drm-sysfs ]]; then
      printf -- '--- /sys/class/drm (fixture) ---\n'
      cat -- "${fixture}/drm-sysfs"
    fi
    return 0
  fi
  probe_display_live
}

extension_result_from_text() {
  local file=$1
  if [[ -f ${file} ]] && grep -F -q 'VK_EXT_map_memory_placed' "${file}"; then
    printf 'yes\n'
  elif [[ -f ${file} ]]; then
    printf 'no\n'
  else
    printf 'unknown\n'
  fi
}

probe_vulkan() {
  section "vulkaninfo --summary"
  if in_fixture; then
    if [[ -f ${fixture}/vulkaninfo-summary ]]; then
      cat -- "${fixture}/vulkaninfo-summary"
    else
      note_missing_command vulkaninfo
    fi
  else
    run_installed 60 vulkaninfo vulkaninfo --summary || true
  fi

  section "VK_EXT_map_memory_placed"
  printf '%s\n' \
    'check: VK_EXT_map_memory_placed. vulkaninfo --summary does not always list device extensions, so a second read-only vulkaninfo run is scanned for this name. The full dump is not written here.'
  if in_fixture; then
    local value
    if [[ -f ${fixture}/vulkaninfo-extension ]]; then
      IFS= read -r value <"${fixture}/vulkaninfo-extension" || true
      case ${value} in
        yes | no | unknown)
          printf 'result: %s\n' "${value}"
          ;;
        *VK_EXT_map_memory_placed*)
          printf 'result: yes\n%s\n' "${value}"
          ;;
        *)
          printf 'result: no\n'
          ;;
      esac
    elif [[ -f ${fixture}/vulkaninfo-summary ]]; then
      printf 'result: %s\n' "$(extension_result_from_text "${fixture}/vulkaninfo-summary")"
    else
      printf 'result: unknown\n'
    fi
    return 0
  fi

  if ! command -v vulkaninfo >/dev/null 2>&1; then
    note_missing_command vulkaninfo
    printf 'result: unknown\n'
    return 0
  fi

  local scan_out scan_err match=""
  scan_out=$(mktemp) || {
    printf 'result: unknown\n'
    return 0
  }
  scan_err=$(mktemp) || {
    printf 'result: unknown\n'
    return 0
  }
  tmp_files+=("${scan_out}" "${scan_err}")
  if command -v timeout >/dev/null 2>&1; then
    timeout --foreground 60s vulkaninfo >"${scan_out}" 2>"${scan_err}"
  else
    vulkaninfo >"${scan_out}" 2>"${scan_err}"
  fi
  local scan_rc=$?
  printf 'scan-exit: %s\n' "${scan_rc}"
  if grep -F -m 1 'VK_EXT_map_memory_placed' "${scan_out}" >"${scan_out}.match"; then
    IFS= read -r match <"${scan_out}.match" || true
  fi
  tmp_files+=("${scan_out}.match")
  if [[ -n ${match} ]]; then
    printf 'result: yes\n%s\n' "${match}"
  elif [[ ${scan_rc} -eq 0 ]]; then
    printf 'result: no\n'
  else
    printf 'result: unknown\n'
    if [[ -s ${scan_err} ]]; then
      printf -- '--- stderr ---\n'
      head -n 80 -- "${scan_err}"
    fi
  fi
}

probe_inputplumber() {
  section "inputplumber device 0 targets list"
  if in_fixture; then
    if [[ -f ${fixture}/inputplumber-version ]]; then
      printf -- '--- inputplumber --version ---\n'
      cat -- "${fixture}/inputplumber-version"
    fi
    if [[ -f ${fixture}/inputplumber-targets ]]; then
      printf -- '--- inputplumber device 0 targets list ---\n'
      cat -- "${fixture}/inputplumber-targets"
    else
      note_missing_command inputplumber
    fi
    return 0
  fi
  if ! command -v inputplumber >/dev/null 2>&1; then
    note_missing_command inputplumber
    return 0
  fi
  printf -- '--- inputplumber --version ---\n'
  run_existing 15 inputplumber --version || true
  printf -- '--- inputplumber device 0 targets list ---\n'
  run_existing 20 inputplumber device 0 targets list || true
}

compat_roots() {
  local home=$1
  local xdg=${XDG_DATA_HOME:-${home}/.local/share}
  printf '%s\n' \
    "/usr/share/steam/compatibilitytools.d" \
    "/usr/lib/steam/compatibilitytools.d" \
    "/usr/lib64/steam/compatibilitytools.d" \
    "${home}/.steam/root/compatibilitytools.d" \
    "${home}/.steam/steam/compatibilitytools.d" \
    "${home}/.local/share/Steam/compatibilitytools.d" \
    "${xdg}/Steam/compatibilitytools.d" \
    "${home}/.var/app/com.valvesoftware.Steam/data/Steam/compatibilitytools.d"
}

fex_roots() {
  printf '%s\n' \
    "/usr/lib/fex-emu" \
    "/usr/lib64/fex-emu" \
    "/usr/libexec/fex-emu"
}

search_tree() {
  local root=$1
  [[ -d ${root} ]] || return 0
  local path base
  while IFS= read -r -d '' path; do
    base=$(basename -- "${path}")
    if is_blocked_path "${path}"; then
      continue
    fi
    if is_wanted_name "${base}"; then
      printf '%s\n' "${path}"
    fi
  done < <(find "${root}" -mindepth 1 -maxdepth 2 \
    \( -type d \( -name config -o -name userdata \) -prune \) -o \
    \( \( -type f -o -type l \) \
      \( -name proton -o -name FEX -o -name FEXBash -o -name FEXInterpreter \
        -o -name FEXServer -o -name FEXRootFSFetcher -o -name FEXGetConfig \
        -o -name fex \) \
      -print0 \))
}

search_path_bins() {
  local dir name candidate
  local -a dirs=()
  local IFS=:
  read -r -a dirs <<< "${PATH:-}" || true
  for dir in "${dirs[@]}"; do
    [[ -n ${dir} && -d ${dir} ]] || continue
    if is_blocked_path "${dir}/"; then
      continue
    fi
    for name in "${binary_names[@]}"; do
      candidate="${dir}/${name}"
      if [[ -e ${candidate} || -L ${candidate} ]] && [[ ! -d ${candidate} ]]; then
        if is_blocked_path "${candidate}"; then
          continue
        fi
        printf '%s\n' "${candidate}"
      fi
    done
  done
}

describe_path() {
  local path=$1
  local base verfile ver
  printf '%s\n' "${path}"
  base=$(basename -- "${path}")
  if [[ ${base} == proton ]]; then
    verfile=$(dirname -- "${path}")/version
    if [[ -f ${verfile} && -r ${verfile} ]] && ! is_blocked_path "${verfile}"; then
      IFS= read -r ver <"${verfile}" || true
      printf '  version: %s\n' "${ver:0:200}"
    fi
    return 0
  fi
  # FEX and FEXBash treat argv as the guest program. FEX --version is the
  # failure recorded on 2026-12-05 (exit 248, "--version: command not found").
  # FEXServer -v is optparse's version action: it prints and exits.
  # FEXGetConfig --version prints GIT_DESCRIBE_STRING and exits.
  if [[ ${base} == FEXServer && -x ${path} ]]; then
    printf '  version command: FEXServer -v\n'
    run_existing 10 "${path}" -v || true
  elif [[ ${base} == FEXGetConfig && -x ${path} ]]; then
    printf '  version command: FEXGetConfig --version\n'
    run_existing 10 "${path}" --version || true
  fi
}

emit_paths() {
  local path line any=0
  while IFS= read -r line; do
    [[ -n ${line} ]] || continue
    any=1
    path=${line}
    describe_path "${path}"
  done
  if [[ ${any} -eq 0 ]]; then
    printf '(none found)\n'
  fi
}

running_home() {
  local entry home user
  if [[ -n ${HOME:-} ]]; then
    printf '%s\n' "${HOME}"
    return 0
  fi
  if ! command -v id >/dev/null 2>&1 || ! command -v getent >/dev/null 2>&1; then
    return 1
  fi
  user=$(id -un)
  entry=$(getent passwd "${user}" || true)
  IFS=: read -r _ _ _ _ _ home _ <<<"${entry}"
  [[ -n ${home} ]] || return 1
  printf '%s\n' "${home}"
}

probe_proton_fex() {
  local home
  section "proton and fex"
  printf '%s\n' \
    'Proton and FEX paths from PATH and Steam compatibilitytools.d. The proton program is not executed. Steam login and config files are left unread.'
  if in_fixture; then
    printf 'source: fixture\n'
    if [[ -s ${fixture}/proton-fex-paths ]]; then
      cat -- "${fixture}/proton-fex-paths"
    else
      printf '(none found)\n'
    fi
    return 0
  fi
  home=$(running_home || true)
  printf 'PATH:\n'
  emit_paths < <(search_path_bins | sort -u || true)
  if [[ -n ${home} ]]; then
    printf 'compatibilitytools:\n'
    emit_paths < <(search_compat_for "${home}" | sort -u || true)
  else
    printf 'compatibilitytools:\n'
    printf 'home directory unavailable\n'
  fi
  printf 'fex directories:\n'
  emit_paths < <(search_fex_dirs | sort -u || true)
}

search_compat_for() {
  local home=$1
  local root
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    search_tree "${root}"
  done < <(compat_roots "${home}")
}

search_fex_dirs() {
  local root
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    search_tree "${root}"
  done < <(fex_roots)
}

probe_missing_summary() {
  section "missing"
  if ((${#faults[@]} > 0)); then
    local msg
    for msg in "${faults[@]}"; do
      printf '%s\n' "${msg}"
    done
    return 1
  fi
  printf 'none\n'
  return 0
}

run_probe() {
  faults=()
  printf 'gtac-retroid probe\n'
  printf 'utc: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if in_fixture; then
    printf 'source: fixture %s\n' "${fixture}"
  else
    printf 'source: live\n'
  fi
  printf '%s\n' 'Steam login and config files are left unread.'
  probe_os_release
  probe_uname
  probe_page_size
  probe_passwd
  probe_session_type
  probe_display
  probe_vulkan
  probe_inputplumber
  probe_proton_fex
  probe_missing_summary
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --help | -h)
        usage
        exit 0
        ;;
      --fixture)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'probe.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        fixture=$2
        shift 2
        ;;
      *)
        printf 'probe.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${fixture} && ! -d ${fixture} ]]; then
    printf 'probe.sh: fixture directory not found: %s\n' "${fixture}" >&2
    exit 2
  fi
}

main() {
  local log_home stamp log rc status
  parse_args "$@"
  umask 077
  log_home=$(running_home) || {
    printf 'probe.sh: cannot resolve the home directory for the log\n' >&2
    exit 1
  }
  if [[ ! -d ${log_home} || ! -w ${log_home} ]]; then
    printf 'probe.sh: home directory is not writable: %s\n' "${log_home}" >&2
    exit 1
  fi
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log="${log_home}/gtac-retroid-probe-${stamp}-$$.log"
  {
    trap cleanup EXIT
    run_probe
    rc=$?
    printf 'log file: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  status=${PIPESTATUS[0]}
  exit "${status}"
}

main "$@"
