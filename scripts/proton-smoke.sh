#!/usr/bin/env bash
# Launch a CI-built 32-bit PE under a Proton the owner already has.
#
# Discovers Proton directories in compatibilitytools.d and in
# steamapps/common on every library listed in libraryfolders.vdf. An
# explicit --proton directory wins. Otherwise the order is a choice:
#   1. a directory named "Proton 11.0 (ARM64)"
#   2. a directory whose name contains "CachyOS"
#   3. any other Proton directory whose name does not contain "Experimental"
#   4. a directory whose name contains "Experimental"
# Armada's homepage names CachyOS Proton 11. The 2026-12-14 device also
# has steamapps/common/"Proton 11.0 (ARM64)". Trying that directory first
# is this script's choice. It is not a measurement of the compatibility
# tool Steam selects for app 12210.
#
# The launch follows the selected directory's toolmanifest.vdf. A
# commandline value that starts with / is a path relative to that tool.
# Steam writes the placeholder %verb% in that command line. For a launch
# this script replaces every %verb% with waitforexitandrun, which is the
# verb Steam uses to start a game. That covers both the runtime token
# --verb=%verb% and the proton token %verb%. When require_tool_appid is
# set, the script reads appmanifest_<id>.acf (installdir only) and
# prepends that runtime's toolmanifest commandline, which on current
# Steam Linux Runtime builds is _v2-entry-point. It does not read
# config.vdf, loginusers.vdf, registry.vdf, ssfn files, or userdata. If
# the manifest chain cannot be followed, it runs "<proton>/proton" run.
#
# The PE is src/smoke/smoke-i686.exe (mingw i686), committed so a device
# without mingw can run it. sha256
# 64cc040b219626dd122fbbbc965e72fec37970cad7d47e75e89020dc189c4f7f.
# It prints "machine: I386", writes a marker, and exits 42. Success is the
# marker file, because Proton may wrap the process exit code. The prefix
# is a throwaway directory under the state dir, never the GTAC client prefix
# (<library>/gtac/prefix) and never steamapps/compatdata/12210.
#
# On 2026-12-14 a manual command with waitforexitandrun substituted ran on
# the Pocket 6 (exit 42, marker written, about 8 seconds). This script's
# own substitution has not been re-run there.
#
# set -e is on. Grep misses are guarded with if.

set -euo pipefail

ps_fixture=""
ps_proton_arg=""
ps_prefix_arg=""
ps_exe_arg=""
ps_force=0
ps_dry_run=0
ps_appid=0
ps_verb=waitforexitandrun
ps_smoke_sha256=64cc040b219626dd122fbbbc965e72fec37970cad7d47e75e89020dc189c4f7f
ps_prefer_dir=""
ps_workdir=""
ps_launch=()
ps_env_assign=()
ps_exe_args=()
ps_extra_env=()

usage() {
  cat <<'EOF'
usage: proton-smoke.sh [--proton DIR] [--prefix DIR] [--exe PATH] [--force] [--dry-run] [--fixture DIR]

Launch the 32-bit smoke PE with Proton. A second run that already has a
good marker exits 0 without launching again.

--proton DIR   Use this Proton directory (the one that contains the proton script).
--prefix DIR   Throwaway STEAM_COMPAT_DATA_PATH. The default is
               $XDG_STATE_HOME/gtac-retroid/smoke-prefix, or
               ~/.local/state/gtac-retroid/smoke-prefix.
               Refuses steamapps/compatdata/12210 and <library>/gtac/prefix.
--exe PATH     PE to run. The default is src/smoke/smoke-i686.exe.
--force        Launch again even when the marker is already good.
--dry-run      Print the command and perform none. Does not write the log.
--fixture DIR  Read DIR/libraryfolders.vdf and DIR/steam-root instead of the
               live Steam install. @FIXTURE@ in the vdf is replaced with DIR.

When --proton is omitted, the documented choice is "Proton 11.0 (ARM64)"
first, then a CachyOS Proton directory, then other non-Experimental
directories, then Experimental. That order is a choice, not the tool
Steam selects for app 12210.
Device behavior: untested on device.
EOF
}

# Invoked from the EXIT trap when a real run is logging.
# shellcheck disable=SC2317,SC2329
ps_cleanup() {
  :
}

ps_running_home() {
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

ps_repo_root() {
  local self dir
  self=${BASH_SOURCE[0]}
  dir=$(cd "$(dirname -- "${self}")/.." && pwd)
  printf '%s\n' "${dir}"
}

ps_parser_py() {
  printf '%s\n' "$(ps_repo_root)/scripts/exe_version.py"
}

ps_state_dir() {
  local home=$1
  printf '%s\n' "${XDG_STATE_HOME:-${home}/.local/state}/gtac-retroid"
}

ps_parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --help | -h)
        usage
        exit 0
        ;;
      --dry-run)
        ps_dry_run=1
        shift
        ;;
      --force)
        ps_force=1
        shift
        ;;
      --proton)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'proton-smoke.sh: --proton needs a directory\n' >&2
          exit 2
        fi
        ps_proton_arg=$2
        shift 2
        ;;
      --prefix)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'proton-smoke.sh: --prefix needs a directory\n' >&2
          exit 2
        fi
        ps_prefix_arg=$2
        shift 2
        ;;
      --exe)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'proton-smoke.sh: --exe needs a path\n' >&2
          exit 2
        fi
        ps_exe_arg=$2
        shift 2
        ;;
      --fixture)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'proton-smoke.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        ps_fixture=$2
        shift 2
        ;;
      *)
        printf 'proton-smoke.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${ps_fixture} && ! -d ${ps_fixture} ]]; then
    printf 'proton-smoke.sh: fixture directory not found: %s\n' "${ps_fixture}" >&2
    exit 2
  fi
}

ps_steam_roots() {
  local home=$1
  local path
  if [[ -n ${ps_fixture} ]]; then
    if [[ -d ${ps_fixture}/steam-root ]]; then
      printf '%s\n' "${ps_fixture}/steam-root"
    fi
    return 0
  fi
  local -a candidates=()
  candidates=(
    "${home}/.local/share/Steam"
    "${home}/.steam/steam"
    "${home}/.steam/root"
    "${XDG_DATA_HOME:-${home}/.local/share}/Steam"
    "${home}/.var/app/com.valvesoftware.Steam/data/Steam"
  )
  for path in "${candidates[@]}"; do
    [[ -d ${path} ]] || continue
    printf '%s\n' "${path}"
  done
}

ps_libraries() {
  local home=$1
  local py
  local -a vdfs=()
  local path
  py=$(ps_parser_py)
  if [[ -n ${ps_fixture} ]]; then
    if [[ -f ${ps_fixture}/libraryfolders.vdf ]]; then
      python3 "${py}" --list-libraries --substitute "${ps_fixture}" "${ps_fixture}/libraryfolders.vdf"
    fi
    return 0
  fi
  vdfs=(
    "${home}/.steam/steam/steamapps/libraryfolders.vdf"
    "${home}/.steam/root/steamapps/libraryfolders.vdf"
    "${home}/.local/share/Steam/steamapps/libraryfolders.vdf"
    "${XDG_DATA_HOME:-${home}/.local/share}/Steam/steamapps/libraryfolders.vdf"
    "${home}/.var/app/com.valvesoftware.Steam/data/Steam/steamapps/libraryfolders.vdf"
  )
  for path in "${vdfs[@]}"; do
    [[ -f ${path} ]] || continue
    python3 "${py}" --list-libraries "${path}"
    return 0
  done
}

ps_vdf_get() {
  local file=$1
  local key=$2
  python3 - "${file}" "${key}" <<'PY'
import re
import sys

path, key = sys.argv[1], sys.argv[2]
try:
    text = open(path, encoding="utf-8", errors="replace").read()
except OSError as error:
    sys.stderr.write("%s\n" % error)
    sys.exit(1)
match = re.search(r'"%s"\s+"((?:\\.|[^"\\])*)"' % re.escape(key), text)
if not match:
    sys.exit(1)
sys.stdout.write(match.group(1).replace('\\"', '"'))
PY
}

ps_is_proton_dir() {
  local dir=$1
  [[ -f ${dir}/proton ]]
}

ps_rank_name() {
  local base=$1
  if [[ ${base} == "Proton 11.0 (ARM64)" ]]; then
    printf '10\n'
  elif [[ ${base} == *[Cc]achy[Oo][Ss]* ]]; then
    printf '20\n'
  elif [[ ${base} == *[Ee]xperimental* ]]; then
    printf '40\n'
  else
    printf '30\n'
  fi
}

ps_collect_proton_dirs() {
  local home=$1
  local place dir had=0
  shopt -q nullglob && had=1
  shopt -s nullglob
  local -a places=()
  local root lib
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    places+=("${root}")
  done < <(ps_steam_roots "${home}")
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    places+=("${lib}")
  done < <(ps_libraries "${home}")
  if [[ -z ${ps_fixture} && -d /usr/share/steam/compatibilitytools.d ]]; then
    places+=("/usr/share/steam")
  fi
  for place in "${places[@]}"; do
    for dir in \
      "${place}/compatibilitytools.d"/* \
      "${place}/steamapps/compatibilitytools.d"/* \
      "${place}/steamapps/common"/*; do
      [[ -d ${dir} ]] || continue
      ps_is_proton_dir "${dir}" || continue
      printf '%s\n' "${dir}"
    done
  done
  if [[ ${had} -eq 0 ]]; then
    shopt -u nullglob
  fi
}

ps_select_proton() {
  local home=$1
  local dir rank best best_rank path
  if [[ -n ${ps_proton_arg} ]]; then
    if [[ ! -d ${ps_proton_arg} ]]; then
      printf 'proton directory not found: %s\n' "${ps_proton_arg}" >&2
      return 1
    fi
    if ! ps_is_proton_dir "${ps_proton_arg}"; then
      printf 'proton directory has no proton script: %s\n' "${ps_proton_arg}" >&2
      return 1
    fi
    printf '%s\n' "${ps_proton_arg}"
    return 0
  fi
  if [[ -n ${ps_prefer_dir} ]]; then
    if [[ -d ${ps_prefer_dir} ]] && ps_is_proton_dir "${ps_prefer_dir}"; then
      printf '%s\n' "${ps_prefer_dir}"
      return 0
    fi
    printf 'prefix proton is not usable: %s\n' "${ps_prefer_dir}" >&2
  fi
  best=""
  best_rank=99
  while IFS= read -r dir; do
    [[ -n ${dir} ]] || continue
    rank=$(ps_rank_name "$(basename -- "${dir}")")
    if [[ -z ${best} || ${rank} -lt ${best_rank} || ( ${rank} -eq ${best_rank} && ${dir} < ${best} ) ]]; then
      best=${dir}
      best_rank=${rank}
    fi
  done < <(ps_collect_proton_dirs "${home}" | awk '!seen[$0]++')
  if [[ -z ${best} ]]; then
    printf 'no Proton directory with a proton script under compatibilitytools.d or steamapps/common\n' >&2
    return 1
  fi
  path=${best}
  printf '%s\n' "${path}"
}

ps_find_appmanifest() {
  local home=$1
  local appid=$2
  local root lib manifest
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    manifest=${root}/steamapps/appmanifest_${appid}.acf
    if [[ -f ${manifest} ]]; then
      printf '%s\n' "${manifest}"
      return 0
    fi
  done < <(ps_steam_roots "${home}")
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    manifest=${lib}/steamapps/appmanifest_${appid}.acf
    if [[ -f ${manifest} ]]; then
      printf '%s\n' "${manifest}"
      return 0
    fi
  done < <(ps_libraries "${home}")
  return 1
}

ps_split_tool_command() {
  local tool=$1
  local line=$2
  local token first=1
  local noglob=0
  local -a words=()
  if [[ $- != *f* ]]; then
    set -f
    noglob=1
  fi
  # Commandline tokens are space-separated in toolmanifest.vdf. The tool
  # directory, which can contain spaces, is applied to the first token only.
  # shellcheck disable=SC2206
  words=(${line})
  if [[ ${noglob} -eq 1 ]]; then
    set +f
  fi
  if ((${#words[@]} == 0)); then
    return 1
  fi
  for token in "${words[@]}"; do
    if [[ ${first} -eq 1 ]]; then
      first=0
      if [[ ${token} == /* ]]; then
        token=${token#/}
        token=${tool}/${token}
      fi
    fi
    # Steam's toolmanifest uses %verb%. A game launch uses waitforexitandrun,
    # including inside --verb=%verb%.
    token=${token//%verb%/${ps_verb}}
    printf '%s\n' "${token}"
  done
}

ps_mentions() {
  local file=$1
  local needle=$2
  if [[ -f ${file} ]] && grep -I -i -q -F -- "${needle}" "${file}"; then
    printf 'yes\n'
  else
    printf 'no\n'
  fi
}

ps_infer_client() {
  local proton_dir=$1
  case ${proton_dir} in
    */steamapps/common/*)
      printf '%s\n' "${proton_dir%%/steamapps/common/*}"
      ;;
    */compatibilitytools.d/*)
      printf '%s\n' "${proton_dir%%/compatibilitytools.d/*}"
      ;;
    *)
      printf '%s\n' "${proton_dir}"
      ;;
  esac
}

ps_client_path() {
  local home=$1
  local proton_dir=$2
  local root
  while IFS= read -r root; do
    if [[ -n ${root} ]]; then
      printf '%s\n' "${root}"
      return 0
    fi
  done < <(ps_steam_roots "${home}")
  ps_infer_client "${proton_dir}"
}

ps_library_paths() {
  local home=$1
  local lib first=1
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    if [[ ${lib} == *:* ]]; then
      printf 'skipping library path that contains a colon: %s\n' "${lib}" >&2
      continue
    fi
    if [[ ${first} -eq 1 ]]; then
      first=0
      printf '%s' "${lib}"
    else
      printf ':%s' "${lib}"
    fi
  done < <(ps_libraries "${home}")
  printf '\n'
}

ps_to_z() {
  local path=$1
  path=${path//\//\\}
  printf 'Z:%s\n' "${path}"
}

ps_refuse_game_prefix() {
  local prefix=$1
  case ${prefix} in
    */steamapps/compatdata/12210 | */steamapps/compatdata/12210/)
      printf 'refusing the app 12210 prefix for the smoke test: %s\n' "${prefix}" >&2
      return 1
      ;;
    */gtac/prefix | */gtac/prefix/)
      printf 'refusing the GTAC client prefix for the smoke test: %s\n' "${prefix}" >&2
      return 1
      ;;
  esac
  return 0
}

# Fills ps_launch and ps_env_assign. Prints the inspection log.
ps_build_launch() {
  local home=$1
  local proton_dir=$2
  local prefix=$3
  local exe=$4
  local client libraries cmdline appid manifest installdir runtime runtime_cmd
  local -a proton_argv=() runtime_argv=()
  local item

  ps_launch=()
  ps_env_assign=()
  client=$(ps_client_path "${home}" "${proton_dir}")
  libraries=$(ps_library_paths "${home}")

  printf 'proton choice: %s\n' "${proton_dir}"
  if [[ -n ${ps_proton_arg} ]]; then
    printf 'selection note: explicit --proton. Not a measurement of the tool Steam selects for app 12210.\n'
  elif [[ -n ${ps_prefer_dir} && ${proton_dir} == "${ps_prefer_dir}" ]]; then
    printf 'selection note: prefix version or config_info names this Proton.\n'
  else
    printf 'selection note: choice, not the tool Steam selects for app 12210. Order is Proton 11.0 (ARM64), then a CachyOS directory, then other non-Experimental directories, then Experimental. Armada'\''s homepage names CachyOS Proton 11.\n'
  fi
  printf 'verb: %s\n' "${ps_verb}"
  printf 'inspect: proton script: %s\n' "${proton_dir}/proton"
  printf 'inspect: proton script mentions fex: %s\n' "$(ps_mentions "${proton_dir}/proton" fex)"
  printf 'inspect: proton script mentions arm64: %s\n' "$(ps_mentions "${proton_dir}/proton" arm64)"

  if [[ -f ${proton_dir}/toolmanifest.vdf ]]; then
    if ! cmdline=$(ps_vdf_get "${proton_dir}/toolmanifest.vdf" commandline); then
      printf 'toolmanifest.vdf has no commandline: %s\n' "${proton_dir}/toolmanifest.vdf" >&2
      return 1
    fi
    printf 'inspect: toolmanifest commandline: %s\n' "${cmdline}"
    printf 'inspect: toolmanifest mentions fex: %s\n' "$(ps_mentions "${proton_dir}/toolmanifest.vdf" fex)"
    appid=""
    if ! appid=$(ps_vdf_get "${proton_dir}/toolmanifest.vdf" require_tool_appid); then
      appid=""
    fi
    printf 'inspect: require_tool_appid: %s\n' "${appid:-none}"
    mapfile -t proton_argv < <(ps_split_tool_command "${proton_dir}" "${cmdline}")
    if [[ -n ${appid} && ${appid} != 0 ]]; then
      manifest=""
      if manifest=$(ps_find_appmanifest "${home}" "${appid}"); then
        if ! installdir=$(ps_vdf_get "${manifest}" installdir); then
          printf 'appmanifest_%s.acf has no installdir\n' "${appid}" >&2
          manifest=""
        else
          runtime=$(dirname -- "${manifest}")/common/${installdir}
          printf 'inspect: runtime: %s\n' "${runtime}"
          case $(basename -- "${runtime}") in
            *[Aa][Rr][Mm]64*)
              printf 'inspect: runtime name contains arm64: yes\n'
              ;;
            *)
              printf 'inspect: runtime name contains arm64: no\n'
              ;;
          esac
          if [[ -f ${runtime}/toolmanifest.vdf ]] && runtime_cmd=$(ps_vdf_get "${runtime}/toolmanifest.vdf" commandline); then
            printf 'inspect: runtime commandline: %s\n' "${runtime_cmd}"
            mapfile -t runtime_argv < <(ps_split_tool_command "${runtime}" "${runtime_cmd}")
            printf 'launch: steam linux runtime entry point, then the proton commandline from toolmanifest.vdf\n'
          else
            printf 'inspect: runtime toolmanifest missing for appid %s\n' "${appid}"
            runtime_argv=()
          fi
        fi
      else
        printf 'inspect: runtime appid %s is not installed (no appmanifest_%s.acf)\n' "${appid}" "${appid}"
      fi
      if ((${#runtime_argv[@]} == 0)); then
        printf 'launch: proton run, because the required runtime command could not be built\n'
        proton_argv=("${proton_dir}/proton" "run")
      fi
    else
      printf 'launch: proton commandline from toolmanifest.vdf, no required runtime\n'
    fi
  else
    printf 'inspect: toolmanifest.vdf: none\n'
    printf 'launch: proton run, because this directory has no toolmanifest.vdf\n'
    proton_argv=("${proton_dir}/proton" "run")
  fi

  if ((${#runtime_argv[@]} > 0)); then
    ps_launch+=("${runtime_argv[@]}")
  fi
  ps_launch+=("${proton_argv[@]}")
  ps_launch+=("${exe}")
  if ((${#ps_exe_args[@]} > 0)); then
    ps_launch+=("${ps_exe_args[@]}")
  fi

  ps_env_assign=(
    "STEAM_COMPAT_DATA_PATH=${prefix}"
    "STEAM_COMPAT_CLIENT_INSTALL_PATH=${client}"
    "STEAM_COMPAT_LIBRARY_PATHS=${libraries}"
    "SteamAppId=${ps_appid}"
    "SteamGameId=${ps_appid}"
  )
  if ((${#ps_extra_env[@]} > 0)); then
    for item in "${ps_extra_env[@]}"; do
      ps_env_assign+=("${item}")
    done
  fi
  printf 'prefix: %s\n' "${prefix}"
  printf 'steam client: %s\n' "${client}"
}

ps_print_command() {
  local item key val arg
  if [[ -n ${ps_workdir} ]]; then
    printf 'command: ( cd %q &&' "${ps_workdir}"
  else
    printf 'command:'
  fi
  for item in "${ps_env_assign[@]}"; do
    key=${item%%=*}
    val=${item#*=}
    printf ' %s=%q' "${key}" "${val}"
  done
  for arg in "${ps_launch[@]}"; do
    printf ' %q' "${arg}"
  done
  if [[ -n ${ps_workdir} ]]; then
    printf ' )\n'
  else
    printf '\n'
  fi
}

ps_export_env() {
  local item key val
  for item in "${ps_env_assign[@]}"; do
    key=${item%%=*}
    val=${item#*=}
    export "${key}=${val}"
  done
}

ps_check_smoke_sha() {
  local file=$1
  local got
  got=$(sha256sum -- "${file}" | awk '{print $1}')
  if [[ ${got} != "${ps_smoke_sha256}" ]]; then
    printf 'smoke exe sha256 mismatch: %s\n' "${file}" >&2
    printf 'got %s\n' "${got}" >&2
    printf 'expected %s\n' "${ps_smoke_sha256}" >&2
    printf 'The clone should contain src/smoke/smoke-i686.exe. This device does not need mingw.\n' >&2
    return 1
  fi
  printf 'smoke exe sha256: %s\n' "${got}"
}

ps_resolve_exe() {
  local home=$1
  local root src out cc
  if [[ -n ${ps_exe_arg} ]]; then
    if [[ ! -f ${ps_exe_arg} ]]; then
      printf 'smoke exe not found: %s\n' "${ps_exe_arg}" >&2
      return 1
    fi
    printf '%s\n' "${ps_exe_arg}"
    return 0
  fi
  root=$(ps_repo_root)
  if [[ -f ${root}/src/smoke/smoke-i686.exe ]]; then
    printf '%s\n' "${root}/src/smoke/smoke-i686.exe"
    return 0
  fi
  src=${root}/src/smoke/smoke.c
  cc=$(command -v i686-w64-mingw32-gcc || true)
  if [[ -z ${cc} || ! -f ${src} ]]; then
    printf 'smoke exe is not beside the script and i686-w64-mingw32-gcc is not on PATH\n' >&2
    return 1
  fi
  if [[ ${ps_dry_run} -eq 1 ]]; then
    printf 'dry-run: would compile %s with i686-w64-mingw32-gcc\n' "${src}" >&2
    printf '%s\n' "$(ps_state_dir "${home}")/smoke-i686.exe"
    return 0
  fi
  out=$(ps_state_dir "${home}")/smoke-i686.exe
  mkdir -p -- "$(ps_state_dir "${home}")"
  "${cc}" -O2 -mconsole -o "${out}" "${src}"
  printf '%s\n' "${out}"
}

ps_marker_ok() {
  local marker=$1
  [[ -f ${marker} ]] || return 1
  grep -q -F -- 'machine: I386' "${marker}" || return 1
  grep -q -F -- 'exit: 42' "${marker}" || return 1
}

ps_main_body() {
  local home=$1
  local exe prefix marker proton_dir rc zmarker
  home=$1
  exe=$(ps_resolve_exe "${home}") || return 1
  printf 'exe: %s\n' "${exe}"
  if [[ -z ${ps_exe_arg} && -f ${exe} ]]; then
    ps_check_smoke_sha "${exe}" || return 1
  fi
  if [[ -n ${ps_prefix_arg} ]]; then
    prefix=${ps_prefix_arg}
  else
    prefix=$(ps_state_dir "${home}")/smoke-prefix
  fi
  ps_refuse_game_prefix "${prefix}" || return 1
  marker=$(ps_state_dir "${home}")/smoke-marker
  printf 'marker: %s\n' "${marker}"
  if [[ ${ps_force} -eq 0 ]] && ps_marker_ok "${marker}"; then
    printf 'already smoked; marker present\n'
    if [[ ${ps_dry_run} -eq 0 ]]; then
      printf 'nothing to launch\n'
      return 0
    fi
    printf 'dry-run: a real run would not launch\n'
  fi
  proton_dir=$(ps_select_proton "${home}") || return 1
  zmarker=$(ps_to_z "${marker}")
  ps_exe_args=(--marker="${zmarker}")
  ps_build_launch "${home}" "${proton_dir}" "${prefix}" "${exe}" || return 1
  printf 'marker windows path: %s\n' "${zmarker}"
  ps_print_command
  if [[ ${ps_dry_run} -eq 1 ]]; then
    printf 'dry-run: prefix was not created\n'
    printf 'dry-run: proton was not started\n'
    return 0
  fi
  mkdir -p -- "${prefix}"
  mkdir -p -- "$(dirname -- "${marker}")"
  ps_export_env
  set +e
  "${ps_launch[@]}"
  rc=$?
  set -e
  printf 'proton exit: %s\n' "${rc}"
  if ps_marker_ok "${marker}"; then
    printf 'success: marker has machine I386 and exit 42\n'
    return 0
  fi
  printf 'smoke marker was not written: %s\n' "${marker}" >&2
  return 1
}

ps_main() {
  local log_home state_dir stamp log rc
  ps_parse_args "$@"
  umask 077
  log_home=$(ps_running_home) || {
    printf 'proton-smoke.sh: cannot resolve the home directory for the log\n' >&2
    exit 1
  }
  state_dir=$(ps_state_dir "${log_home}")
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log=${state_dir}/proton-smoke-${stamp}-$$.log
  if [[ ${ps_dry_run} -eq 1 ]]; then
    ps_main_body "${log_home}"
    rc=$?
    printf 'log file: %s\n' "${log}"
    printf 'dry-run: log file was not written\n'
    exit "${rc}"
  fi
  mkdir -p -- "${state_dir}"
  {
    trap ps_cleanup EXIT
    ps_main_body "${log_home}"
    rc=$?
    printf 'log file: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  rc=${PIPESTATUS[0]}
  exit "${rc}"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  ps_main "$@"
fi
