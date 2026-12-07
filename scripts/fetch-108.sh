#!/usr/bin/env bash
# Owner-only wrapper for Steam's download_depot of GTA IV 1.0.8.0.
#
# The download itself is Steam's console command, run by the signed-in owner.
# This script does not accept a username or password, does not fetch a
# third-party copy of the game, and does not delete the Complete Edition
# folder. After a verified 1.0.8.0 copy exists, --remove-ce opens Steam's
# own uninstall URL. The default answer to that prompt is no.
#
# Confirmed ids, from the June 2026 Steam guide
# (steamcommunity.com/sharedfiles/filedetails/?id=3749927783) and SteamDB's
# previously-seen row for depot 12211 dated 2 May 2018:
#   download_depot 12210 12211 7948020046445760716
# The same guide's completion line is steamapps/content/app_12210/depot_12211.
# No source read for this script names a second GTA IV data depot for that
# manifest. Standalone Episodes from Liberty City (app 12220, depot 12221)
# is a different download and is not requested here.
#
# DepotDownloader (github.com/SteamRE/DepotDownloader) is an optional
# third-party program that logs into Steam as the owner. This script does
# not run it.
#
# Device behavior: untested on device.
#
# set -e is off so a missing python3 is reported without skipping the
# printed Steam command.

set -uo pipefail

APP_ID=12210
DEPOT_ID=12211
MANIFEST_ID=7948020046445760716
EXPECTED_VERSION=1.0.8.0
STEAM_COMMAND="download_depot ${APP_ID} ${DEPOT_ID} ${MANIFEST_ID}"
UNINSTALL_URL="steam://uninstall/${APP_ID}"

fixture=""
do_fetch=0
dry_run=0
remove_ce=0
timeout_secs=1800

usage() {
  cat <<EOF
usage: fetch-108.sh [--fetch] [--dry-run] [--fixture DIR] [--remove-ce] [--timeout SECS]

Prints Steam's console command for the owner's 1.0.8.0 depot and, with
--fetch, copies that download to a folder outside steamapps. The copy is
kept only when scripts/exe_version.py reports file version ${EXPECTED_VERSION}.

  ${STEAM_COMMAND}

Default (no --fetch) prints the command and does not poll, copy, or uninstall.
--fetch      Poll library steamapps/content folders, then copy and verify.
--dry-run    Print every step and perform none.
--fixture DIR
             Read DIR/libraryfolders.vdf instead of the live Steam files.
             @FIXTURE@ in that file is replaced with DIR.
--remove-ce  After a verified ${EXPECTED_VERSION} copy, open ${UNINSTALL_URL}.
             Without this flag, a terminal prompts and the default is no.
             The game folder is not deleted by this script.
--timeout N  Seconds to wait for the depot download (default ${timeout_secs}).

GTAIV_108_DIR overrides the destination. When the Steam library is on
/run/media/<owner>/<label>, the default destination is that drive's
gtaiv-1080 directory. Device behavior: untested on device.
EOF
}

# Invoked from the EXIT trap in the logging pipeline.
# shellcheck disable=SC2317,SC2329
cleanup() {
  local f
  if ((${#tmp_files[@]} > 0)); then
    for f in "${tmp_files[@]}"; do
      rm -f -- "${f}"
    done
  fi
}

tmp_files=()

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

parser_py() {
  local self dir
  self=${BASH_SOURCE[0]}
  if [[ -f ${self} ]]; then
    dir=$(cd "$(dirname -- "${self}")" && pwd)
    if [[ -f ${dir}/exe_version.py ]]; then
      printf '%s\n' "${dir}/exe_version.py"
      return 0
    fi
  fi
  return 1
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --help | -h)
        usage
        exit 0
        ;;
      --fetch)
        do_fetch=1
        shift
        ;;
      --dry-run)
        dry_run=1
        shift
        ;;
      --remove-ce)
        remove_ce=1
        shift
        ;;
      --fixture)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'fetch-108.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        fixture=$2
        shift 2
        ;;
      --timeout)
        if [[ $# -lt 2 || ! ${2:-} =~ ^[0-9]+$ ]]; then
          printf 'fetch-108.sh: --timeout needs a number of seconds\n' >&2
          exit 2
        fi
        timeout_secs=$2
        shift 2
        ;;
      *)
        printf 'fetch-108.sh: unknown argument: %s\n' "$1" >&2
        printf 'This script does not accept a username or password.\n' >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${fixture} && ! -d ${fixture} ]]; then
    printf 'fetch-108.sh: fixture directory not found: %s\n' "${fixture}" >&2
    exit 2
  fi
}

print_sources() {
  cat <<EOF
Steam command (owner account, Steam's own console):
  ${STEAM_COMMAND}
App ${APP_ID}, depot ${DEPOT_ID}, manifest ${MANIFEST_ID}.
Source: Steam guide 3749927783 (June 2026) calls this the 2018-05-02 build, game version 1.0.8.0.
SteamDB's previously-seen row for depot ${DEPOT_ID} dates that manifest id 2 May 2018.
The guide's completion directory is steamapps/content/app_${APP_ID}/depot_${DEPOT_ID}.
Additional GTA IV data depots for this manifest: none confirmed. This script does not poll any other depot id.
Standalone Episodes from Liberty City is app 12220 / depot 12221 in that same guide and is not part of this command.
Optional DepotDownloader: a third-party Steam login client. This script does not run it and does not take credentials. Sign in yourself if you use it, with the same three ids.
EOF
}

print_instructions() {
  cat <<EOF
Steam's console cannot be driven from this script.
1. Sign in to the Steam client with the account that owns app ${APP_ID}.
2. On Linux, quit Steam and start it as: steam -console
   Or open: steam://open/console
3. Paste this line into that console:
   ${STEAM_COMMAND}
4. Wait until Steam prints Depot download complete. The client shows no progress bar.
5. Run this script again with --fetch
The download needs ownership of app ${APP_ID}. Whether the Complete Edition files have to stay installed for that command is unverified.
EOF
}

vdf_args() {
  local home=$1
  local path
  local -a candidates=()
  if [[ -n ${fixture} ]]; then
    if [[ -f ${fixture}/libraryfolders.vdf ]]; then
      printf '%s\n' "${fixture}/libraryfolders.vdf"
    fi
    return 0
  fi
  candidates=(
    "${home}/.steam/steam/steamapps/libraryfolders.vdf"
    "${home}/.steam/root/steamapps/libraryfolders.vdf"
    "${home}/.local/share/Steam/steamapps/libraryfolders.vdf"
    "${XDG_DATA_HOME:-${home}/.local/share}/Steam/steamapps/libraryfolders.vdf"
    "${home}/.var/app/com.valvesoftware.Steam/data/Steam/steamapps/libraryfolders.vdf"
  )
  for path in "${candidates[@]}"; do
    [[ -f ${path} ]] || continue
    printf '%s\n' "${path}"
  done
}

load_libraries() {
  local py=$1
  local home=$2
  local -a vdfs=()
  mapfile -t vdfs < <(vdf_args "${home}")
  if ((${#vdfs[@]} == 0)); then
    return 0
  fi
  if [[ -n ${fixture} ]]; then
    python3 "${py}" --list-libraries --substitute "${fixture}" "${vdfs[@]}"
  else
    python3 "${py}" --list-libraries "${vdfs[@]}"
  fi
}

mount_for() {
  local lib=$1
  local mount
  mount=$(printf '%s\n' "${lib}" | sed -n 's|^\(/run/media/[^/][^/]*/[^/][^/]*\).*|\1|p')
  if [[ -n ${mount} ]]; then
    printf '%s\n' "${mount}"
    return 0
  fi
  if [[ -n ${fixture} ]]; then
    mount=$(printf '%s\n' "${lib}" | sed -n 's|^\(.*/media/[^/][^/]*\).*|\1|p')
    if [[ -n ${mount} ]]; then
      printf '%s\n' "${mount}"
      return 0
    fi
  fi
  return 1
}

ce_exe_for() {
  printf '%s\n' "$1/steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe"
}

depot_exe_for() {
  printf '%s\n' "$1/steamapps/content/app_${APP_ID}/depot_${DEPOT_ID}/GTAIV/GTAIV.exe"
}

dest_for() {
  local lib=$1
  local home=$2
  local mount
  if [[ -n ${GTAIV_108_DIR:-} ]]; then
    printf '%s\n' "${GTAIV_108_DIR}"
    return 0
  fi
  if mount=$(mount_for "${lib}"); then
    printf '%s/gtaiv-1080\n' "${mount}"
    return 0
  fi
  printf '%s/Games/gtaiv-1080\n' "${home}"
}

refuse_dest() {
  local dest=$1
  case ${dest} in
    */steamapps | */steamapps/*)
      printf 'refusing destination inside steamapps: %s\n' "${dest}"
      return 1
      ;;
  esac
  return 0
}

file_version_of() {
  local py=$1
  local exe=$2
  local line
  line=$(python3 "${py}" --file "${exe}" | sed -n 's/^file version: //p')
  printf '%s\n' "${line}"
}

version_is_expected() {
  local py=$1
  local exe=$2
  local version
  [[ -f ${exe} ]] || return 1
  version=$(file_version_of "${py}" "${exe}")
  [[ ${version} == "${EXPECTED_VERSION}" ]]
}

pick_library() {
  local lib ce
  for lib in "$@"; do
    ce=$(ce_exe_for "${lib}")
    if [[ -f ${ce} ]]; then
      printf '%s\n' "${lib}"
      return 0
    fi
  done
  for lib in "$@"; do
    if mount_for "${lib}" >/dev/null; then
      printf '%s\n' "${lib}"
      return 0
    fi
  done
  if [[ $# -gt 0 ]]; then
    printf '%s\n' "$1"
  fi
}

find_depot_exe() {
  local lib candidate
  for lib in "$@"; do
    candidate=$(depot_exe_for "${lib}")
    if [[ -f ${candidate} ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  return 1
}

maybe_uninstall() {
  local verified=$1
  local answer
  if [[ ${verified} -ne 1 ]]; then
    if [[ ${remove_ce} -eq 1 ]]; then
      printf 'refusing Steam uninstall until a verified %s copy exists\n' "${EXPECTED_VERSION}"
      return 1
    fi
    return 0
  fi
  if [[ ${remove_ce} -eq 0 && ${dry_run} -eq 0 && -z ${fixture} && -r /dev/tty ]]; then
    printf 'Uninstall Complete Edition app %s through Steam (%s)? [y/N] ' "${APP_ID}" "${UNINSTALL_URL}"
    IFS= read -r answer </dev/tty || answer=""
    case ${answer} in
      y | Y | yes | YES)
        remove_ce=1
        ;;
      *)
        printf 'Leaving the Complete Edition install in place.\n'
        return 0
        ;;
    esac
  elif [[ ${remove_ce} -eq 0 ]]; then
    printf 'Complete Edition uninstall not requested. Pass --remove-ce to open %s.\n' "${UNINSTALL_URL}"
    return 0
  fi
  printf 'Steam uninstall URL: %s\n' "${UNINSTALL_URL}"
  printf 'This script does not delete the Complete Edition folder.\n'
  if [[ ${dry_run} -eq 1 || -n ${fixture} ]]; then
    printf 'not launching Steam\n'
    return 0
  fi
  if command -v steam >/dev/null 2>&1; then
    steam "${UNINSTALL_URL}"
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "${UNINSTALL_URL}"
  else
    printf 'Open %s in a Steam client that is already signed in.\n' "${UNINSTALL_URL}"
    return 1
  fi
}

copy_depot() {
  local depot_exe=$1
  local dest=$2
  local src_dir stage
  src_dir=$(dirname -- "${depot_exe}")
  case ${src_dir} in
    */steamapps/common/*)
      printf 'refusing to copy the installed Complete Edition tree: %s\n' "${src_dir}"
      return 1
      ;;
  esac
  refuse_dest "${dest}" || return 1
  stage=${dest}/GTAIV
  if [[ -e ${stage} ]]; then
    printf 'destination already exists and was not verified as %s: %s\n' "${EXPECTED_VERSION}" "${stage}"
    return 1
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: would copy %s to %s\n' "${src_dir}" "${stage}"
    return 0
  fi
  mkdir -p -- "${dest}"
  cp -a -- "${src_dir}" "${stage}"
  printf 'copied %s to %s\n' "${src_dir}" "${stage}"
}

run_fetch() {
  local py=$1
  local home=$2
  local -a libs=()
  local lib dest depot_exe ce version verified=0
  mapfile -t libs < <(load_libraries "${py}" "${home}")
  printf 'libraries:\n'
  if ((${#libs[@]} == 0)); then
    printf '(none found)\n'
  else
    printf '%s\n' "${libs[@]}"
  fi
  if ((${#libs[@]} > 0)); then
    lib=$(pick_library "${libs[@]}")
  else
    lib=""
  fi
  if [[ -n ${lib} ]]; then
    dest=$(dest_for "${lib}" "${home}")
    printf 'library for destination: %s\n' "${lib}"
  else
    dest=${GTAIV_108_DIR:-${home}/Games/gtaiv-1080}
  fi
  printf 'destination: %s\n' "${dest}"
  refuse_dest "${dest}" || return 1
  if [[ -n ${lib} ]]; then
    ce=$(ce_exe_for "${lib}")
    if [[ -f ${ce} ]]; then
      printf 'Complete Edition exe: %s\n' "${ce}"
    fi
  fi

  if version_is_expected "${py}" "${dest}/GTAIV/GTAIV.exe"; then
    printf 'verified %s already at %s\n' "${EXPECTED_VERSION}" "${dest}/GTAIV/GTAIV.exe"
    printf 'nothing to copy\n'
    verified=1
    maybe_uninstall "${verified}"
    return $?
  fi

  print_instructions
  if [[ ${dry_run} -eq 0 && ${do_fetch} -eq 0 ]]; then
    if [[ ${remove_ce} -eq 1 ]]; then
      printf 'refusing Steam uninstall until a verified %s copy exists\n' "${EXPECTED_VERSION}"
      return 1
    fi
    printf 'not fetching: pass --fetch after the Steam console download finishes\n'
    return 0
  fi

  if [[ ${dry_run} -eq 1 ]]; then
    if [[ -n ${lib} ]]; then
      printf 'dry-run: would watch %s\n' "$(depot_exe_for "${lib}")"
    fi
    printf 'dry-run: would copy into %s and require file version %s\n' "${dest}" "${EXPECTED_VERSION}"
    printf 'dry-run: would not launch Steam\n'
    return 0
  fi

  local deadline
  deadline=$((SECONDS + timeout_secs))
  while true; do
    if depot_exe=$(find_depot_exe "${libs[@]}"); then
      break
    fi
    if [[ -n ${fixture} || ${timeout_secs} -eq 0 || ${SECONDS} -ge ${deadline} ]]; then
      printf 'depot exe not found under steamapps/content/app_%s/depot_%s\n' "${APP_ID}" "${DEPOT_ID}"
      return 1
    fi
    printf 'waiting for depot %s\n' "${DEPOT_ID}"
    sleep 5
  done
  printf 'depot exe: %s\n' "${depot_exe}"
  version=$(file_version_of "${py}" "${depot_exe}")
  printf 'depot file version: %s\n' "${version}"
  if [[ ${version} != "${EXPECTED_VERSION}" ]]; then
    printf 'error: depot file version is %s, expected %s\n' "${version:-unknown}" "${EXPECTED_VERSION}"
    printf 'The Complete Edition install was not changed.\n'
    return 1
  fi
  copy_depot "${depot_exe}" "${dest}" || return 1
  if ! version_is_expected "${py}" "${dest}/GTAIV/GTAIV.exe"; then
    printf 'error: copied exe is not file version %s\n' "${EXPECTED_VERSION}"
    return 1
  fi
  printf 'verified %s at %s\n' "${EXPECTED_VERSION}" "${dest}/GTAIV/GTAIV.exe"
  maybe_uninstall 1
}

main_body() {
  local home py rc
  printf 'gtac-retroid fetch-108\n'
  printf 'utc: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'device: untested on device\n'
  if [[ -n ${fixture} ]]; then
    printf 'source: fixture %s\n' "${fixture}"
  elif [[ ${dry_run} -eq 1 ]]; then
    printf 'source: dry-run\n'
  else
    printf 'source: live\n'
  fi
  print_sources
  home=$(running_home || true)
  if [[ -z ${home} ]]; then
    printf 'cannot resolve the home directory\n'
    return 1
  fi
  if ! py=$(parser_py); then
    printf 'missing file: scripts/exe_version.py beside this script\n'
    print_instructions
    return 1
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'missing command: python3\n'
    print_instructions
    return 1
  fi
  run_fetch "${py}" "${home}"
  rc=$?
  return "${rc}"
}

main() {
  local log_home state_dir stamp log rc status
  parse_args "$@"
  umask 077
  log_home=$(running_home) || {
    printf 'fetch-108.sh: cannot resolve the home directory for the log\n' >&2
    exit 1
  }
  state_dir=${XDG_STATE_HOME:-${log_home}/.local/state}/gtac-retroid
  if [[ ${dry_run} -eq 0 ]]; then
    mkdir -p -- "${state_dir}"
  fi
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log="${state_dir}/fetch-108-${stamp}-$$.log"
  if [[ ${dry_run} -eq 1 ]]; then
    main_body
    rc=$?
    printf 'log file: %s\n' "${log}"
    printf 'dry-run: log file was not written\n'
    exit "${rc}"
  fi
  {
    trap cleanup EXIT
    main_body
    rc=$?
    printf 'log file: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  status=${PIPESTATUS[0]}
  exit "${status}"
}

main "$@"
