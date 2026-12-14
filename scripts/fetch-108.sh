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
content_to=""
# Steam's own line for this depot was "5258 files, 13678 MB". 16 GB is the
# free-space bar so a partial fill of the internal disk is not started.
NEED_FREE_BYTES=16000000000
STEAM_DEPOT_FILES=5258
STEAM_DEPOT_MB=13678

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
--content-to DIR
             Quit Steam first. Move steamrtarm64/steamapps/content to DIR
             and symlink the old path at DIR. A second run with the same
             link is a no-op. Refuses to run while Steam is running.

GTAIV_108_DIR overrides the destination. When the Steam library is on
/run/media/<owner>/<label>, the default destination is that drive's
gtaiv-1080 directory. The script does not start the download instructions
when the filesystem that would receive the depot has under 16 GB free.
Device behavior: untested on device.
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
      --content-to)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'fetch-108.sh: --content-to needs a directory\n' >&2
          exit 2
        fi
        content_to=$2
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
4. Wait until the depot tree is complete. Steam has logged "Depot download complete" on an incomplete tree (2026-12-14, internal disk full). This script does not treat that line as proof.
5. Run this script again with --fetch
The download needs ownership of app ${APP_ID}. Whether the Complete Edition files have to stay installed for that command is unverified.
On the steamrtarm64 client the files land in <steam-root>/steamrtarm64/steamapps/content, which on this device is under the small /var/home filesystem unless that content directory is a symlink.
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

steam_roots() {
  local home=$1
  local path
  if [[ -n ${fixture} ]]; then
    if [[ -d ${fixture}/steam-root ]]; then
      printf '%s\n' "${fixture}/steam-root"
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

steam_running() {
  local pid comm
  local had=0
  shopt -q nullglob && had=1
  shopt -s nullglob
  for pid in /proc/[0-9]*; do
    comm=$(cat "${pid}/comm" 2>/dev/null || true)
    case ${comm} in
      steam | steam.sh)
        [[ ${had} -eq 1 ]] || shopt -u nullglob
        return 0
        ;;
    esac
  done
  [[ ${had} -eq 1 ]] || shopt -u nullglob
  return 1
}

prompt_ok() {
  if [[ -t 0 ]]; then
    return 0
  fi
  if { : </dev/tty; } 2>/dev/null; then
    return 0
  fi
  return 1
}

existing_parent() {
  local path=$1
  while [[ -n ${path} && ${path} != "/" && ! -e ${path} ]]; do
    path=$(dirname -- "${path}")
  done
  printf '%s\n' "${path}"
}

free_bytes() {
  local path=$1
  local target free
  if [[ -n ${fixture} && -f ${fixture}/free-bytes ]]; then
    tr -d '[:space:]' <"${fixture}/free-bytes"
    return 0
  fi
  target=$(existing_parent "${path}")
  if [[ -L ${target} || -e ${target} ]]; then
    target=$(readlink -f -- "${target}" 2>/dev/null || printf '%s' "${target}")
  fi
  free=$(df -B1 -P "${target}" 2>/dev/null | awk 'NR==2 {print $4}')
  printf '%s\n' "${free}"
}

space_is_short() {
  local free=$1
  [[ ${free} =~ ^[0-9]+$ ]] || return 0
  ((free < NEED_FREE_BYTES))
}

print_content_move_help() {
  local root=$1
  cat <<EOF
Do not start download_depot until the filesystem that receives it has ${NEED_FREE_BYTES} bytes free.
Steam reported this depot as ${STEAM_DEPOT_FILES} files and ${STEAM_DEPOT_MB} MB. On 2026-12-14 the steamrtarm64 client wrote it under its own steamapps/content on the internal /var/home disk, filled that disk, and still logged Depot download complete for an incomplete tree.
Quit Steam first (steam -shutdown), then move that content directory onto the SD card and symlink it. With the Steam root at ${root}:

  steam -shutdown
  mkdir -p /run/media/<owner>/<label>/steamapps
  mv ${root}/steamrtarm64/steamapps/content /run/media/<owner>/<label>/steamapps/content
  ln -s /run/media/<owner>/<label>/steamapps/content ${root}/steamrtarm64/steamapps/content

The same move is --content-to /run/media/<owner>/<label>/steamapps/content after Steam has quit. A second run that already has that symlink is a no-op.
EOF
}

receive_dir() {
  local home=$1
  local root content
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    content=${root}/steamrtarm64/steamapps/content
    if [[ -L ${content} ]]; then
      readlink -f -- "${content}"
      return 0
    fi
    if [[ -d ${content} ]]; then
      printf '%s\n' "${content}"
      return 0
    fi
    if [[ -d ${root}/steamrtarm64/steamapps ]]; then
      printf '%s\n' "${root}/steamrtarm64/steamapps"
      return 0
    fi
    if [[ -d ${root} ]]; then
      printf '%s\n' "${root}"
      return 0
    fi
  done < <(steam_roots "${home}")
  printf '%s\n' "${home}"
}

primary_steam_root() {
  local home=$1
  local root found=""
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    if [[ -d ${root}/steamrtarm64 ]]; then
      printf '%s\n' "${root}"
      return 0
    fi
    if [[ -z ${found} ]]; then
      found=${root}
    fi
  done < <(steam_roots "${home}")
  if [[ -n ${found} ]]; then
    printf '%s\n' "${found}"
    return 0
  fi
  return 1
}

relocate_content() {
  local home=$1
  local dest=$2
  local root link parent target want
  if ! root=$(primary_steam_root "${home}"); then
    printf 'no Steam root found for --content-to\n'
    return 1
  fi
  if steam_running; then
    printf 'Steam is running. Quit it with steam -shutdown before --content-to.\n'
    return 1
  fi
  link=${root}/steamrtarm64/steamapps/content
  parent=$(dirname -- "${link}")
  if [[ -L ${link} ]]; then
    target=$(readlink -f -- "${link}")
    want=$(readlink -f -- "${dest}" 2>/dev/null || printf '%s' "${dest}")
    if [[ ${target} == "${want}" ]]; then
      printf 'content symlink already points at %s\n' "${dest}"
      return 0
    fi
    printf 'content symlink points at %s, not %s\n' "${target}" "${dest}"
    return 1
  fi
  if [[ -d ${link} && -e ${dest} ]]; then
    printf 'both %s and %s exist; not moving either\n' "${link}" "${dest}"
    return 1
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: would move %s to %s and symlink it\n' "${link}" "${dest}"
    return 0
  fi
  mkdir -p -- "${parent}"
  if [[ -d ${link} ]]; then
    mkdir -p -- "$(dirname -- "${dest}")"
    mv -- "${link}" "${dest}"
  elif [[ ! -e ${dest} ]]; then
    mkdir -p -- "${dest}"
  fi
  ln -s -- "${dest}" "${link}"
  printf 'linked %s -> %s\n' "${link}" "${dest}"
}

depot_root_of() {
  local exe=$1
  local dir=${exe}
  dir=$(dirname -- "${dir}")
  dir=$(dirname -- "${dir}")
  printf '%s\n' "${dir}"
}

steamapps_of_depot_exe() {
  local dir=$1
  dir=$(dirname -- "${dir}")
  dir=$(dirname -- "${dir}")
  dir=$(dirname -- "${dir}")
  dir=$(dirname -- "${dir}")
  dir=$(dirname -- "${dir}")
  printf '%s\n' "${dir}"
}

state_file_blocks() {
  local exe=$1
  local steamapps depot_root state
  steamapps=$(steamapps_of_depot_exe "${exe}")
  depot_root=$(depot_root_of "${exe}")
  local -a candidates=()
  candidates=(
    "${steamapps}/downloading/state_${APP_ID}_${DEPOT_ID}.patch"
    "${depot_root}/state_${APP_ID}_${DEPOT_ID}.patch"
  )
  for state in "${candidates[@]}"; do
    [[ -f ${state} ]] || continue
    printf 'incomplete: %s is still present\n' "${state}"
    if grep -a -F -q 'missing' "${state}"; then
      printf 'incomplete: %s contains the missing sentinel\n' "${state}"
    fi
    return 0
  done
  return 1
}

completeness_limits() {
  local min_files min_bytes
  if [[ -n ${fixture} && -f ${fixture}/completeness.min ]]; then
    read -r min_files min_bytes <"${fixture}/completeness.min"
  elif [[ -n ${fixture} ]]; then
    min_files=1
    min_bytes=1
  else
    min_files=5200
    min_bytes=13000000000
  fi
  printf '%s %s\n' "${min_files}" "${min_bytes}"
}

depot_is_complete() {
  local py=$1
  local exe=$2
  local depot_root count bytes limits min_files min_bytes version
  depot_root=$(depot_root_of "${exe}")
  if state_file_blocks "${exe}"; then
    return 1
  fi
  version=$(file_version_of "${py}" "${exe}")
  printf 'depot file version: %s\n' "${version}"
  if [[ ${version} != "${EXPECTED_VERSION}" ]]; then
    printf 'error: depot file version is %s, expected %s\n' "${version:-unknown}" "${EXPECTED_VERSION}"
    return 1
  fi
  count=$(find "${depot_root}" -type f | wc -l | tr -d '[:space:]')
  bytes=$(du -sb "${depot_root}" | awk '{print $1}')
  limits=$(completeness_limits)
  min_files=${limits%% *}
  min_bytes=${limits##* }
  printf 'depot size: %s files, %s bytes (Steam reported %s files and %s MB)\n' \
    "${count}" "${bytes}" "${STEAM_DEPOT_FILES}" "${STEAM_DEPOT_MB}"
  if [[ ${count} -lt ${min_files} || ${bytes} -lt ${min_bytes} ]]; then
    printf 'error: depot looks incomplete. Steam has logged Depot download complete for a short tree.\n'
    return 1
  fi
  return 0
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
  local home=$1
  shift
  local lib candidate root
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    candidate=${root}/steamrtarm64/steamapps/content/app_${APP_ID}/depot_${DEPOT_ID}/GTAIV/GTAIV.exe
    if [[ -f ${candidate} ]]; then
      printf 'steamrtarm64|%s\n' "${candidate}"
      return 0
    fi
  done < <(steam_roots "${home}")
  for lib in "$@"; do
    candidate=$(depot_exe_for "${lib}")
    if [[ -f ${candidate} ]]; then
      printf 'library|%s\n' "${candidate}"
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
  if [[ ${remove_ce} -eq 0 && ${dry_run} -eq 0 && -z ${fixture} ]] && prompt_ok; then
    printf 'Uninstall Complete Edition app %s through Steam (%s)? [y/N] ' "${APP_ID}" "${UNINSTALL_URL}"
    if [[ -t 0 ]]; then
      IFS= read -r answer || answer=""
    else
      IFS= read -r answer </dev/tty || answer=""
    fi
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
    printf 'non-interactive: leaving Complete Edition in place\n'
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

  local receive free_receive free_dest
  receive=$(receive_dir "${home}")
  free_receive=$(free_bytes "${receive}")
  free_dest=$(free_bytes "${dest}")
  printf 'depot filesystem: %s free bytes %s\n' "${receive}" "${free_receive}"
  printf 'destination filesystem free bytes: %s\n' "${free_dest}"
  if space_is_short "${free_receive}" || space_is_short "${free_dest}"; then
    printf 'warning: under %s bytes free for the %s MB depot\n' "${NEED_FREE_BYTES}" "${STEAM_DEPOT_MB}"
    if root=$(primary_steam_root "${home}"); then
      print_content_move_help "${root}"
    else
      print_content_move_help "<steam-root>"
    fi
    return 1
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

  local deadline found_line found_kind
  deadline=$((SECONDS + timeout_secs))
  while true; do
    if found_line=$(find_depot_exe "${home}" "${libs[@]}"); then
      break
    fi
    if [[ -n ${fixture} || ${timeout_secs} -eq 0 || ${SECONDS} -ge ${deadline} ]]; then
      printf 'depot exe not found under steamrtarm64/steamapps/content or library steamapps/content/app_%s/depot_%s\n' "${APP_ID}" "${DEPOT_ID}"
      return 1
    fi
    printf 'waiting for depot %s\n' "${DEPOT_ID}"
    sleep 5
  done
  found_kind=${found_line%%|*}
  depot_exe=${found_line#*|}
  printf 'found depot (%s): %s\n' "${found_kind}" "${depot_exe}"
  if ! depot_is_complete "${py}" "${depot_exe}"; then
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
  if [[ -n ${content_to} ]]; then
    relocate_content "${home}" "${content_to}" || return 1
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
