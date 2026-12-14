#!/usr/bin/env bash
# Install the official GTA Connected client into Steam's app 12210 prefix.
#
# The only download is the client link on https://gtaconnected.com/downloads/
# as fetched 2026-12-14:
#   Grand Theft Auto Connected 1.10.2 (Online Installer)
#   https://gtaconnected.com/downloads/client/GTAC-Setup.zip
#   sha256 42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d
# The zip's only member is GTAC-Setup.exe
#   sha256 35580b48986e128c364bd2ec9889d58758f09e9a445fbf02e65a82e5735c629a
# HTTP Last-Modified on that response was Wed, 28 Oct 2026 22:15:23 GMT.
# https://gtaconnected.com/versions/client/ lists 1.10.2 dated 2026-11-10.
# The page calls this file an online installer. The exe is a PE32 GUI
# "Mod Launcher Installer" (PDB ModLauncherInstaller). It is not NSIS
# (no NullsoftInst) and not Inno Setup (no "Inno Setup"). Its UTF-16
# strings include the switch /silent, which is also what it writes as
# Uninstall.exe /silent. This script passes /silent only when the
# downloaded bytes still classify as that type.
#
# The stub does not contain a plaintext payload URL or a settings-file
# schema. The downloads page says the online installer downloads the
# latest version when it runs. The host of that later request is unknown
# until a device log shows it. This script refuses any fetch whose host
# is not gtaconnected.com, and it never fetches a URL other than the pin.
#
# The launcher's Game EXE Path is a GUI field on the GTA Connected wiki.
# This script does not write a launcher config. It prints the verified
# 1.0.8.0 GTAIV.exe when it can see one.
#
# lightwo (1 September 2023, https://blog.lightwo.net/gta-connected-gtaiv-on-linux.html)
# found that fsync and esync stopped the client, and that -availablevidmem
# 2452.0 has to be on the launcher command line. Those are opt-in flags
# here, not defaults. Whether 1.10.2 still needs them is unknown.
#
# Proton is selected by scripts/proton-smoke.sh. Installer and launcher
# runs both use that script's launch, which replaces the toolmanifest
# placeholder %verb% with waitforexitandrun. Device behavior: untested.

set -euo pipefail

script_dir=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/proton-smoke.sh
source "${script_dir}/proton-smoke.sh"

CLIENT_URL=https://gtaconnected.com/downloads/client/GTAC-Setup.zip
CLIENT_PAGE_VERSION=1.10.2
ZIP_SHA256=42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d
EXE_SHA256=35580b48986e128c364bd2ec9889d58758f09e9a445fbf02e65a82e5735c629a
EXE_NAME=GTAC-Setup.exe
RECORDED_TYPE=modlauncher
APP_ID=12210
ALLOWED_HOST=gtaconnected.com

fixture=""
dry_run=0
proton_arg=""
prefix_arg=""
do_launch=0
do_reinstall=0
do_gui=0
no_fsync=0
no_esync=0
do_vidmem=0
check_url=""
classify_path=""
partial=""
gtac_switches=()

usage() {
  cat <<EOF
usage: install-gtac-client.sh [--dry-run] [--fixture DIR] [--proton DIR] [--prefix DIR]
       [--launch] [--reinstall] [--gui] [--no-fsync] [--no-esync] [--availablevidmem]
       [--check-url URL] [--classify FILE]

Download the pinned GTA Connected ${CLIENT_PAGE_VERSION} online installer from
${ALLOWED_HOST} and run it in the app ${APP_ID} Proton prefix. A prefix that
already contains Launcher.exe is left alone. --reinstall runs the installer
again. --launch starts Launcher.exe with the same Proton selection as
scripts/proton-smoke.sh.

--dry-run    Print the download and the Proton command. Perform neither.
--prefix DIR Use this prefix instead of steamapps/compatdata/${APP_ID}.
--proton DIR Passed through to the Proton selection.
--gui        Do not pass a silent switch. The installer window has to be
             completed by hand. Use this if /silent does not leave a
             Launcher.exe.
--no-fsync   On --launch only, set PROTON_NO_FSYNC=1.
--no-esync   On --launch only, set PROTON_NO_ESYNC=1.
--availablevidmem
             On --launch only, add -availablevidmem 2452.0.
--check-url URL
             Exit 0 if URL is https on ${ALLOWED_HOST}, else exit 1.
             Downloads nothing.
--classify FILE
             Print nsis, inno, modlauncher, or unknown from the file bytes.

The silent switch is chosen from the bytes: NSIS /S, Inno /VERYSILENT
/SUPPRESSMSGBOXES /NORESTART, or Mod Launcher Installer /silent. Any other
file is not given a guessed switch.
Device behavior: untested on device.
EOF
}

# Invoked from the EXIT trap while a real run is logging.
# shellcheck disable=SC2317,SC2329
gtac_cleanup() {
  if [[ -n ${partial} && -f ${partial} ]]; then
    rm -f -- "${partial}"
  fi
}

gtac_parse_args() {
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
      --launch)
        do_launch=1
        shift
        ;;
      --reinstall)
        do_reinstall=1
        shift
        ;;
      --gui)
        do_gui=1
        shift
        ;;
      --no-fsync)
        no_fsync=1
        shift
        ;;
      --no-esync)
        no_esync=1
        shift
        ;;
      --availablevidmem)
        do_vidmem=1
        shift
        ;;
      --fixture)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-gtac-client.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        fixture=$2
        shift 2
        ;;
      --proton)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-gtac-client.sh: --proton needs a directory\n' >&2
          exit 2
        fi
        proton_arg=$2
        shift 2
        ;;
      --prefix)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-gtac-client.sh: --prefix needs a directory\n' >&2
          exit 2
        fi
        prefix_arg=$2
        shift 2
        ;;
      --check-url)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-gtac-client.sh: --check-url needs a URL\n' >&2
          exit 2
        fi
        check_url=$2
        shift 2
        ;;
      --classify)
        if [[ $# -lt 2 || -z ${2:-} ]]; then
          printf 'install-gtac-client.sh: --classify needs a file\n' >&2
          exit 2
        fi
        classify_path=$2
        shift 2
        ;;
      *)
        printf 'install-gtac-client.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${fixture} && ! -d ${fixture} ]]; then
    printf 'install-gtac-client.sh: fixture directory not found: %s\n' "${fixture}" >&2
    exit 2
  fi
}

gtac_url_ok() {
  python3 - "${1}" <<'PY'
import sys
from urllib.parse import urlsplit

url = sys.argv[1]
if any(ch in url for ch in " \t\r\n"):
    sys.exit(1)
try:
    parts = urlsplit(url)
except ValueError:
    sys.exit(1)
if parts.scheme != "https":
    sys.exit(1)
if parts.username is not None or parts.password is not None:
    sys.exit(1)
if parts.port not in (None, 443):
    sys.exit(1)
if parts.hostname != "gtaconnected.com":
    sys.exit(1)
PY
}

gtac_check_url() {
  local url=$1
  if gtac_url_ok "${url}"; then
    printf 'accepted: %s\n' "${url}"
    return 0
  fi
  printf 'refused: %s\n' "${url}" >&2
  return 1
}

gtac_classify() {
  local file=$1
  python3 - "${file}" <<'PY'
import sys

path = sys.argv[1]
try:
    data = open(path, "rb").read()
except OSError as error:
    sys.stderr.write("%s\n" % error)
    sys.exit(1)
nsis = b"NullsoftInst" in data
inno = b"Inno Setup" in data
mod = "/silent".encode("utf-16le") in data
kinds = [name for name, hit in (("nsis", nsis), ("inno", inno), ("modlauncher", mod)) if hit]
if len(kinds) != 1:
    sys.stdout.write("unknown\n")
else:
    sys.stdout.write(kinds[0] + "\n")
PY
}

gtac_fill_switches() {
  local type=$1
  gtac_switches=()
  case ${type} in
    nsis)
      gtac_switches=(/S)
      ;;
    inno)
      gtac_switches=(/VERYSILENT /SUPPRESSMSGBOXES /NORESTART)
      ;;
    modlauncher)
      gtac_switches=(/silent)
      ;;
    *)
      return 1
      ;;
  esac
}

gtac_find_prefix() {
  local home=$1
  local lib root
  if [[ -n ${prefix_arg} ]]; then
    printf '%s\n' "${prefix_arg}"
    return 0
  fi
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    if [[ -d ${lib}/steamapps/compatdata/${APP_ID} ]]; then
      printf '%s\n' "${lib}/steamapps/compatdata/${APP_ID}"
      return 0
    fi
  done < <(ps_libraries "${home}")
  while IFS= read -r root; do
    [[ -n ${root} ]] || continue
    if [[ -d ${root}/steamapps/compatdata/${APP_ID} ]]; then
      printf '%s\n' "${root}/steamapps/compatdata/${APP_ID}"
      return 0
    fi
  done < <(ps_steam_roots "${home}")
  return 1
}

gtac_find_launcher() {
  local prefix=$1
  local rel found
  local -a rels=(
    "pfx/drive_c/Program Files/GTA Connected/Launcher.exe"
    "pfx/drive_c/Program Files (x86)/GTA Connected/Launcher.exe"
  )
  for rel in "${rels[@]}"; do
    if [[ -f ${prefix}/${rel} ]]; then
      printf '%s\n' "${prefix}/${rel}"
      return 0
    fi
  done
  if [[ -d ${prefix} ]]; then
    found=$(find "${prefix}" -type f -iname 'Launcher.exe' -print -quit 2>/dev/null || true)
    if [[ -n ${found} ]]; then
      printf '%s\n' "${found}"
      return 0
    fi
  fi
  return 1
}

gtac_print_game_exe() {
  local home=$1
  local py lib candidate report
  py=$(ps_parser_py)
  candidate=""
  if [[ -n ${GTAIV_108_DIR:-} && -f ${GTAIV_108_DIR}/GTAIV/GTAIV.exe ]]; then
    candidate=${GTAIV_108_DIR}/GTAIV/GTAIV.exe
  else
    while IFS= read -r lib; do
      [[ -n ${lib} ]] || continue
      if [[ -f ${lib}/gtaiv-1080/GTAIV/GTAIV.exe ]]; then
        candidate=${lib}/gtaiv-1080/GTAIV/GTAIV.exe
        break
      fi
    done < <(ps_libraries "${home}")
  fi
  if [[ -n ${candidate} ]]; then
    report=$(python3 "${py}" --file "${candidate}" || true)
    printf '%s\n' "${report}"
    if grep -q -F -- 'file version: 1.0.8.0' <<<"${report}"; then
      printf 'game exe candidate: %s\n' "${candidate}"
    else
      printf 'game exe candidate rejected (file version is not 1.0.8.0): %s\n' "${candidate}"
    fi
  else
    printf 'game exe candidate: none\n'
  fi
  printf 'this script does not write a launcher config\n'
  printf 'Game EXE Path is a GUI field. The wiki documents it; the online installer stub has no settings schema.\n'
}

gtac_session_env() {
  local uid runtime wayland display
  uid=$(id -u)
  runtime=${XDG_RUNTIME_DIR:-/run/user/${uid}}
  wayland=${WAYLAND_DISPLAY:-wayland-1}
  display=${DISPLAY:-:0}
  printf '%s\n' "XDG_RUNTIME_DIR=${runtime}" "WAYLAND_DISPLAY=${wayland}" "DISPLAY=${display}"
}

gtac_launch_extra() {
  local line
  ps_extra_env=()
  while IFS= read -r line; do
    [[ -n ${line} ]] || continue
    ps_extra_env+=("${line}")
  done < <(gtac_session_env)
  if [[ ${no_fsync} -eq 1 ]]; then
    ps_extra_env+=(PROTON_NO_FSYNC=1)
  fi
  if [[ ${no_esync} -eq 1 ]]; then
    ps_extra_env+=(PROTON_NO_ESYNC=1)
  fi
}

# Installer and launcher both call this. %verb% becomes waitforexitandrun.
gtac_run_proton() {
  local home=$1
  local prefix=$2
  local exe=$3
  local proton_dir rc
  ps_fixture=${fixture}
  ps_proton_arg=${proton_arg}
  ps_appid=${APP_ID}
  proton_dir=$(ps_select_proton "${home}") || return 1
  ps_build_launch "${home}" "${proton_dir}" "${prefix}" "${exe}" || return 1
  ps_print_command
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: proton was not started\n'
    return 0
  fi
  ps_export_env
  set +e
  "${ps_launch[@]}"
  rc=$?
  set -e
  printf 'proton exit: %s\n' "${rc}"
  return "${rc}"
}

gtac_sha256() {
  local file=$1
  local expect=$2
  local got
  got=$(sha256sum -- "${file}" | awk '{print $1}')
  if [[ ${got} != "${expect}" ]]; then
    printf 'sha256 mismatch for %s\n' "${file}" >&2
    printf 'got %s\n' "${got}" >&2
    printf 'expected %s\n' "${expect}" >&2
    return 1
  fi
  printf 'sha256 ok %s %s\n' "${expect}" "${file}"
}

gtac_extract() {
  local zip=$1
  local dest=$2
  python3 - "${zip}" "${dest}" "${EXE_NAME}" <<'PY'
import sys
import zipfile

archive, dest, expected = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    zf = zipfile.ZipFile(archive)
except zipfile.BadZipFile as error:
    sys.stderr.write("%s\n" % error)
    sys.exit(1)
names = zf.namelist()
if names != [expected]:
    sys.stderr.write("refusing zip members: %s\n" % ", ".join(names))
    sys.exit(1)
info = zf.getinfo(expected)
if info.file_size > 50000000 or info.file_size <= 0:
    sys.stderr.write("refusing zip member size %s\n" % info.file_size)
    sys.exit(1)
zf.extract(expected, dest)
PY
}

gtac_download() {
  local cache=$1
  local zip exe final host
  zip=${cache}/${EXE_NAME%.exe}.zip
  exe=${cache}/${EXE_NAME}
  printf 'pinned url: %s\n' "${CLIENT_URL}"
  printf 'pinned zip sha256: %s\n' "${ZIP_SHA256}"
  printf 'pinned exe sha256: %s\n' "${EXE_SHA256}"
  printf 'downloads page label: Grand Theft Auto Connected %s (Online Installer)\n' "${CLIENT_PAGE_VERSION}"
  printf 'payload url: not present as text in the pinned stub. The downloads page says the online installer downloads the latest version when run. That later host is unknown until a device log shows it.\n'
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: would download %s\n' "${CLIENT_URL}"
    printf 'recorded installer type: %s\n' "${RECORDED_TYPE}"
    printf 'dry-run: a real run classifies the downloaded exe and refuses the recorded silent switch if the type differs\n'
    return 0
  fi
  mkdir -p -- "${cache}"
  if [[ -f ${zip} ]]; then
    if gtac_sha256 "${zip}" "${ZIP_SHA256}"; then
      printf 'zip already cached\n'
    else
      rm -f -- "${zip}"
    fi
  fi
  if [[ ! -f ${zip} ]]; then
    if ! gtac_url_ok "${CLIENT_URL}"; then
      printf 'refusing pinned url host\n' >&2
      return 1
    fi
    partial=${zip}.partial
    final=$(curl -fsSL --proto '=https' --proto-redir '=https' --max-redirs 5 \
      -A 'gtac-retroid/client' \
      -o "${partial}" -w '%{url_effective}' \
      "${CLIENT_URL}")
    printf 'url effective: %s\n' "${final}"
    host=$(python3 - "${final}" <<'PY'
import sys
from urllib.parse import urlsplit
print(urlsplit(sys.argv[1]).hostname or "")
PY
)
    if ! gtac_url_ok "${final}"; then
      printf 'refusing redirect host: %s\n' "${host}" >&2
      rm -f -- "${partial}"
      partial=""
      return 1
    fi
    mv -- "${partial}" "${zip}"
    partial=""
    gtac_sha256 "${zip}" "${ZIP_SHA256}" || {
      rm -f -- "${zip}"
      return 1
    }
  fi
  gtac_extract "${zip}" "${cache}"
  gtac_sha256 "${exe}" "${EXE_SHA256}" || {
    rm -f -- "${exe}"
    return 1
  }
  printf 'installer: %s\n' "${exe}"
}

gtac_main_body() {
  local home=$1
  local prefix launcher exe type report cache line
  ps_fixture=${fixture}
  printf 'client version label: %s\n' "${CLIENT_PAGE_VERSION}"
  printf 'official host: %s\n' "${ALLOWED_HOST}"
  printf 'opt-in flags are off unless requested: --no-fsync, --no-esync, --availablevidmem\n'
  printf 'display defaults: WAYLAND_DISPLAY=wayland-1 and DISPLAY=:0 are the 2026-12-14 SSH session, used only when those variables are unset. XDG_RUNTIME_DIR comes from id -u.\n'
  if ! prefix=$(gtac_find_prefix "${home}"); then
    printf 'app %s prefix not found. Pass --prefix, or launch the game once in Steam so it creates steamapps/compatdata/%s.\n' "${APP_ID}" "${APP_ID}" >&2
    return 1
  fi
  printf 'prefix: %s\n' "${prefix}"
  if [[ ${dry_run} -eq 0 && ! -d ${prefix} ]]; then
    printf 'prefix does not exist: %s\n' "${prefix}" >&2
    return 1
  fi
  if [[ ${dry_run} -eq 1 && ! -d ${prefix} ]]; then
    printf 'dry-run: prefix does not exist yet: %s\n' "${prefix}"
  fi
  gtac_print_game_exe "${home}"

  launcher=""
  if launcher=$(gtac_find_launcher "${prefix}"); then
    printf 'launcher: %s\n' "${launcher}"
    report=$(python3 "$(ps_parser_py)" --file "${launcher}" || true)
    printf '%s\n' "${report}"
  else
    printf 'launcher: not installed\n'
    launcher=""
  fi

  cache=$(ps_state_dir "${home}")/cache
  if [[ -n ${launcher} && ${do_reinstall} -eq 0 ]]; then
    printf 'already installed\n'
    printf 'nothing to install\n'
  else
    gtac_download "${cache}" || return 1
    exe=${cache}/${EXE_NAME}
    if [[ ${dry_run} -eq 1 ]]; then
      type=${RECORDED_TYPE}
    else
      type=$(gtac_classify "${exe}")
      printf 'classified installer type: %s\n' "${type}"
      if [[ ${type} != "${RECORDED_TYPE}" ]]; then
        printf 'refusing to install: downloaded exe classified as %s, pin recorded %s\n' "${type}" "${RECORDED_TYPE}" >&2
        return 1
      fi
    fi
    printf 'installer type: %s\n' "${type}"
    if [[ ${do_gui} -eq 1 ]]; then
      gtac_switches=()
      printf 'gui: not passing a silent switch\n'
    elif ! gtac_fill_switches "${type}"; then
      printf 'installer type %s has no silent switch in this script\n' "${type}"
      printf 'Run again with --gui and complete the installer window.\n'
      if [[ ${dry_run} -eq 0 ]]; then
        return 1
      fi
      printf 'dry-run: would not launch the installer\n'
      return 0
    fi
    if ((${#gtac_switches[@]} > 0)); then
      printf 'silent args: %s\n' "${gtac_switches[*]}"
    fi
    ps_exe_args=("${gtac_switches[@]+"${gtac_switches[@]}"}")
    # fsync, esync, and -availablevidmem apply to the launcher, not the installer.
    ps_extra_env=()
    while IFS= read -r line; do
      ps_extra_env+=("${line}")
    done < <(gtac_session_env)
    gtac_run_proton "${home}" "${prefix}" "${exe}" || return 1
    if [[ ${dry_run} -eq 0 ]]; then
      if launcher=$(gtac_find_launcher "${prefix}"); then
        printf 'launcher: %s\n' "${launcher}"
      else
        printf 'Launcher.exe was not found after the installer.\n'
        printf 'If /silent did not finish, run again with --gui and complete the window.\n'
        launcher=""
      fi
    fi
  fi

  if [[ ${do_launch} -eq 1 ]]; then
    if [[ -z ${launcher} ]]; then
      printf 'launch follows install when Launcher.exe is present\n'
      if [[ ${dry_run} -eq 0 ]]; then
        return 1
      fi
      return 0
    fi
    ps_exe_args=()
    if [[ ${do_vidmem} -eq 1 ]]; then
      ps_exe_args+=(-availablevidmem 2452.0)
    fi
    gtac_launch_extra
    gtac_run_proton "${home}" "${prefix}" "${launcher}" || return 1
  fi
}

gtac_main() {
  local log_home state_dir stamp log rc
  gtac_parse_args "$@"
  if [[ -n ${check_url} ]]; then
    gtac_check_url "${check_url}"
    exit $?
  fi
  if [[ -n ${classify_path} ]]; then
    gtac_classify "${classify_path}"
    exit $?
  fi
  umask 077
  log_home=$(ps_running_home) || {
    printf 'install-gtac-client.sh: cannot resolve the home directory for the log\n' >&2
    exit 1
  }
  state_dir=$(ps_state_dir "${log_home}")
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log=${state_dir}/install-gtac-${stamp}-$$.log
  if [[ ${dry_run} -eq 1 ]]; then
    gtac_main_body "${log_home}"
    rc=$?
    printf 'log file: %s\n' "${log}"
    printf 'dry-run: log file was not written\n'
    exit "${rc}"
  fi
  mkdir -p -- "${state_dir}"
  {
    trap gtac_cleanup EXIT
    gtac_main_body "${log_home}"
    rc=$?
    printf 'log file: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  rc=${PIPESTATUS[0]}
  exit "${rc}"
}

gtac_main "$@"
