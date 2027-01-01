#!/usr/bin/env bash
# Install the official GTA Connected client into the Steam-independent GTAC prefix.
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
# The launcher stores the game exe in the Wine registry, not in a config
# file the stub describes. When a GTAIV.exe verifies as 1.0.8.0, this
# script sets HKCU\Software\Jack's Mini Network\Grand Theft Auto Connected\
# Grand Theft Auto IV "Game EXE Path" to a Z:\ path. Z: is the prefix's
# dosdevices link to /. A D: path depends on Proton's drive mapping.
#
# lightwo (1 September 2023, https://blog.lightwo.net/gta-connected-gtaiv-on-linux.html)
# found that fsync and esync stopped the client, and that -availablevidmem
# 2452.0 has to be on the launcher command line. Those are opt-in flags
# here, not defaults. Whether 1.10.2 still needs them is unknown.
#
# Proton is selected by scripts/proton-smoke.sh. Installer and launcher
# runs both use that script's launch, which replaces the toolmanifest
# placeholder %verb% with waitforexitandrun.
#
# Measured 2026-12-14 on the Pocket 6: /silent installed under
# drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/
# install.manifest line 1 is "ModLauncherInstaller 1" and line 2 is the
# version. The launcher opens only when its working directory is that
# folder. The game path is HKCU\...\Grand Theft Auto IV "Game EXE Path"
# in pfx/user.reg. The install also writes Uninstall\GTAC DisplayVersion.
# The 2026-12-14 prefix version file named GE-Proton11-11. A different Proton
# logs an upgrade and continues. The default prefix is now
# <library>/gtac/prefix, not steamapps/compatdata/12210.
#
# Device behavior of this revision: untested.

set -euo pipefail

script_dir=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/proton-smoke.sh
source "${script_dir}/proton-smoke.sh"
# shellcheck source=scripts/gtac-session.sh
source "${script_dir}/gtac-session.sh"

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
gtac_prefix_version=""
gtac_game_exe=""
gtac_display_version=""
gtac_game_exe_path=""
gtac_reg_install_dir=""
gtac_reg_game=""
GTAC_INSTALL_REL="pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
GTAC_ROOT_KEY='HKCU\Software\Jack'\''s Mini Network\Grand Theft Auto Connected'
GTAC_GAME_KEY='HKCU\Software\Jack'\''s Mini Network\Grand Theft Auto Connected\Grand Theft Auto IV'
GTAC_GAME_VALUE=gta:iv

usage() {
  cat <<EOF
usage: install-gtac-client.sh [--dry-run] [--fixture DIR] [--proton DIR] [--prefix DIR]
       [--launch] [--reinstall] [--gui] [--no-fsync] [--no-esync] [--availablevidmem]
       [--check-url URL] [--classify FILE]

Download the pinned GTA Connected ${CLIENT_PAGE_VERSION} online installer from
${ALLOWED_HOST} and run it in the Steam-independent GTAC Proton prefix
(<library>/gtac/prefix). A prefix that already contains Launcher.exe is left
alone. --reinstall runs the installer again. --launch starts Launcher.exe
with the same Proton selection as scripts/proton-smoke.sh.

--dry-run    Print the download and the Proton command. Perform neither.
--prefix DIR Use this prefix instead of <library>/gtac/prefix.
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

# Default prefix is <library>/gtac/prefix. steamapps/compatdata/12210 is not
# selected, even when Steam recreates that folder empty.
gtac_find_prefix() {
  local home=$1
  local lib
  if [[ -n ${prefix_arg} ]]; then
    printf '%s\n' "${prefix_arg}"
    return 0
  fi
  if [[ -n ${GTAC_PFX:-} ]]; then
    printf '%s\n' "${GTAC_PFX}"
    return 0
  fi
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    if [[ -e ${lib}/gtaiv-1080/GTAIV ]]; then
      gtac_prefix_for_library "${lib}"
      return 0
    fi
  done < <(ps_libraries "${home}")
  while IFS= read -r lib; do
    [[ -n ${lib} ]] || continue
    gtac_prefix_for_library "${lib}"
    return 0
  done < <(ps_libraries "${home}")
  gtac_prefix_for_library "$(gtac_default_library)"
}

gtac_find_manifest() {
  local prefix=$1
  local candidate found line
  candidate=${prefix}/${GTAC_INSTALL_REL}/install.manifest
  if [[ -f ${candidate} ]]; then
    printf '%s\n' "${candidate}"
    return 0
  fi
  if [[ ! -d ${prefix} ]]; then
    return 1
  fi
  while IFS= read -r found; do
    [[ -n ${found} ]] || continue
    line=$(sed -n '1p' "${found}" | tr -d '\r')
    if [[ ${line} == ModLauncherInstaller* ]]; then
      printf '%s\n' "${found}"
      return 0
    fi
  done < <(find "${prefix}" -type f -name install.manifest -print 2>/dev/null || true)
  return 1
}

gtac_manifest_field() {
  local file=$1
  local number=$2
  sed -n "${number}p" "${file}" | tr -d '\r'
}

gtac_read_prefix_files() {
  local file=$1
  local text
  if [[ ! -f ${file} ]]; then
    printf 'none\n'
    return 0
  fi
  text=$(tr '\n' ' ' <"${file}" | tr -d '\r')
  if ((${#text} > 400)); then
    text=${text:0:400}
  fi
  printf '%s\n' "${text}"
}

# Prefer the Proton named by config_info, then by the prefix version file.
# Sets ps_prefer_dir. Prints the files either way.
gtac_prefer_prefix_proton() {
  local home=$1
  local prefix=$2
  local info dir base proton_version best
  ps_prefer_dir=""
  gtac_prefix_version=""
  if [[ -f ${prefix}/version ]]; then
    gtac_prefix_version=$(sed -n '1p' "${prefix}/version" | tr -d '\r')
  fi
  info=$(gtac_read_prefix_files "${prefix}/config_info")
  printf 'prefix version: %s\n' "${gtac_prefix_version:-none}"
  printf 'prefix config_info: %s\n' "${info}"
  best=""
  if [[ ${info} != "none" ]]; then
    while IFS= read -r dir; do
      [[ -n ${dir} ]] || continue
      if printf '%s\n' "${info}" | grep -q -F -- "${dir}"; then
        if [[ -z ${best} || ${#dir} -gt ${#best} ]]; then
          best=${dir}
        fi
      fi
    done < <(ps_collect_proton_dirs "${home}" | awk '!seen[$0]++')
  fi
  if [[ -n ${best} ]]; then
    ps_prefer_dir=${best}
    printf 'proton from prefix config_info: %s\n' "${best}"
    return 0
  fi
  if [[ -z ${gtac_prefix_version} ]]; then
    return 0
  fi
  while IFS= read -r dir; do
    [[ -n ${dir} ]] || continue
    base=$(basename -- "${dir}")
    proton_version=""
    if [[ -f ${dir}/version ]]; then
      proton_version=$(tr '\n' ' ' <"${dir}/version" | tr -d '\r')
    fi
    if { [[ -n ${proton_version} ]] && printf '%s\n' "${proton_version}" | grep -q -F -- "${gtac_prefix_version}"; } \
      || printf '%s\n' "${gtac_prefix_version}" | grep -q -F -- "${base}"; then
      ps_prefer_dir=${dir}
      printf 'proton from prefix version: %s\n' "${dir}"
      return 0
    fi
  done < <(ps_collect_proton_dirs "${home}" | awk '!seen[$0]++')
  printf 'prefix version %s did not match an installed Proton directory\n' "${gtac_prefix_version}"
}

gtac_warn_prefix_mismatch() {
  local proton_dir=$1
  local proton_version="" base
  [[ -n ${gtac_prefix_version} ]] || return 0
  base=$(basename -- "${proton_dir}")
  if [[ -f ${proton_dir}/version ]]; then
    proton_version=$(tr '\n' ' ' <"${proton_dir}/version" | tr -d '\r')
  fi
  if { [[ -n ${proton_version} ]] && printf '%s\n' "${proton_version}" | grep -q -F -- "${gtac_prefix_version}"; } \
    || printf '%s\n' "${gtac_prefix_version}" | grep -q -F -- "${base}"; then
    return 0
  fi
  printf 'warning: prefix version %s does not match %s. Proton may upgrade the prefix.\n' "${gtac_prefix_version}" "${base}"
  printf 'On 2026-12-14, Proton 11.0 (ARM64) on a GE-Proton11-11 prefix logged "Upgrading prefix from GE-Proton11-11 to 11.0-100", "Prefix has an invalid version?!", and "wine: failed to start C:\\windows\\sysarm32\\rundll32.exe: c0000135", and continued.\n'
}

gtac_print_game_exe() {
  local home=$1
  local py lib candidate report
  py=$(ps_parser_py)
  gtac_game_exe=""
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
      gtac_game_exe=${candidate}
      printf 'game exe candidate: %s\n' "${candidate}"
    else
      printf 'game exe candidate rejected (file version is not 1.0.8.0): %s\n' "${candidate}"
    fi
  else
    printf 'game exe candidate: none\n'
  fi
  printf 'Game EXE Path is a registry value. It is set to a Z:\\ path only when the exe file version is 1.0.8.0.\n'
}

gtac_load_user_reg() {
  local prefix=$1
  local reg=${prefix}/pfx/user.reg
  local key val
  gtac_display_version=""
  gtac_game_exe_path=""
  gtac_reg_install_dir=""
  gtac_reg_game=""
  if [[ ! -f ${reg} ]]; then
    printf 'user.reg DisplayVersion: none\n'
    printf 'user.reg Game EXE Path: none\n'
    printf 'user.reg Installation Directory: none\n'
    printf 'user.reg Game: none\n'
    return 0
  fi
  while IFS=$'\t' read -r key val; do
    case ${key} in
      display_version) gtac_display_version=${val} ;;
      game_exe_path) gtac_game_exe_path=${val} ;;
      installation_directory) gtac_reg_install_dir=${val} ;;
      game) gtac_reg_game=${val} ;;
    esac
  done < <(python3 - "${reg}" <<'PY'
import sys

path = sys.argv[1]
raw = open(path, "rb").read()
if raw.startswith(b"\xff\xfe"):
    text = raw.decode("utf-16le", errors="replace")
else:
    text = raw.decode("utf-8", errors="replace")

def unescape(value):
    return value.replace("\\\\", "\\")

section = ""
display = ""
game = ""
install_dir = ""
selected = ""
for line in text.splitlines():
    line = line.strip()
    if line.startswith("[") and "]" in line:
        section = line[1:line.index("]")].replace("\\\\", "\\")
        continue
    if "=" not in line or not line.startswith('"'):
        continue
    name, rest = line.split("=", 1)
    name = name.strip().strip('"')
    if rest.startswith('"') and rest.endswith('"') and len(rest) >= 2:
        value = unescape(rest[1:-1])
    else:
        value = rest
    folded = section.lower()
    if folded.endswith("\\uninstall\\gtac") and name == "DisplayVersion":
        display = value
    if folded.endswith("\\grand theft auto connected\\grand theft auto iv") and name == "Game EXE Path":
        game = value
    if folded.endswith("\\grand theft auto connected") and name == "Installation Directory":
        install_dir = value
    if folded.endswith("\\grand theft auto connected") and name == "Game":
        selected = value

sys.stdout.write("display_version\t%s\n" % display)
sys.stdout.write("game_exe_path\t%s\n" % game)
sys.stdout.write("installation_directory\t%s\n" % install_dir)
sys.stdout.write("game\t%s\n" % selected)
PY
)
  printf 'user.reg DisplayVersion: %s\n' "${gtac_display_version:-none}"
  printf 'user.reg Game EXE Path: %s\n' "${gtac_game_exe_path:-none}"
  printf 'user.reg Installation Directory: %s\n' "${gtac_reg_install_dir:-none}"
  printf 'user.reg Game: %s\n' "${gtac_reg_game:-none}"
}

gtac_paths_match() {
  python3 - "${1}" "${2}" <<'PY'
import sys
def norm(path):
    return path.replace("/", "\\").rstrip("\\").lower()
sys.exit(0 if norm(sys.argv[1]) == norm(sys.argv[2]) and sys.argv[1] and sys.argv[2] else 1)
PY
}

gtac_set_game_exe() {
  local home=$1
  local prefix=$2
  local z saved rc line
  if [[ -z ${gtac_game_exe} ]]; then
    printf 'game exe path: not set (no verified 1.0.8.0 exe)\n'
    return 0
  fi
  z=$(ps_to_z "${gtac_game_exe}")
  printf 'game exe windows path: %s\n' "${z}"
  if [[ -n ${gtac_game_exe_path} ]] && gtac_paths_match "${gtac_game_exe_path}" "${z}"; then
    printf 'game exe path already set\n'
    return 0
  fi
  if [[ -n ${gtac_game_exe_path} ]]; then
    printf 'game exe path differs from the verified 1.0.8.0 Z: path: %s\n' "${gtac_game_exe_path}"
  fi
  ps_exe_args=(
    add
    "${GTAC_GAME_KEY}"
    /v "Game EXE Path"
    /t REG_SZ
    /d "${z}"
    /f
  )
  ps_extra_env=()
  while IFS= read -r line; do
    [[ -n ${line} ]] || continue
    ps_extra_env+=("${line}")
  done < <(gtac_session_env)
  saved=${ps_verb}
  ps_verb=run
  ps_workdir=""
  set +e
  gtac_run_proton "${home}" "${prefix}" reg
  rc=$?
  set -e
  ps_verb=${saved}
  ps_workdir=""
  return "${rc}"
}

# A fresh client install defaulted the launcher to GTA III. Write Game=gta:iv
# in pfx/user.reg so a second run is a no-op and --dry-run writes nothing.
gtac_set_game() {
  local prefix=$1
  local reg=${prefix}/pfx/user.reg
  local status current=""
  if [[ -f ${reg} ]]; then
    current=$(python3 - "${reg}" <<'PY'
import sys

path = sys.argv[1]
raw = open(path, "rb").read()
if raw.startswith(b"\xff\xfe"):
    text = raw.decode("utf-16le", errors="replace")
else:
    text = raw.decode("utf-8", errors="replace")

section = ""
selected = ""
for line in text.splitlines():
    line = line.strip()
    if line.startswith("[") and "]" in line:
        section = line[1:line.index("]")].replace("\\\\", "\\")
        continue
    if "=" not in line or not line.startswith('"'):
        continue
    name, rest = line.split("=", 1)
    name = name.strip().strip('"')
    if rest.startswith('"') and rest.endswith('"') and len(rest) >= 2:
        value = rest[1:-1].replace("\\\\", "\\")
    else:
        value = rest
    if section.lower().endswith("\\grand theft auto connected") and name == "Game":
        selected = value
sys.stdout.write(selected)
PY
)
  else
    current=${gtac_reg_game}
  fi
  if [[ ${current} == "${GTAC_GAME_VALUE}" ]]; then
    printf 'game already set: %s\n' "${GTAC_GAME_VALUE}"
    return 0
  fi
  if [[ -n ${current} ]]; then
    printf 'game differs from %s: %s\n' "${GTAC_GAME_VALUE}" "${current}"
  fi
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: would set Game=%s under %s\n' "${GTAC_GAME_VALUE}" "${GTAC_ROOT_KEY}"
    return 0
  fi
  if [[ ! -f ${reg} ]]; then
    printf 'game: user.reg is missing, Game was not set\n'
    return 0
  fi
  status=$(python3 - "${reg}" "${GTAC_GAME_VALUE}" <<'PY'
import pathlib
import sys
import time

path = pathlib.Path(sys.argv[1])
want = sys.argv[2]
raw = path.read_bytes()
if raw.startswith(b"\xff\xfe"):
    text = raw.decode("utf-16le", errors="replace")
    encoding = "utf-16le"
else:
    text = raw.decode("utf-8", errors="replace")
    encoding = "utf-8"

nl = "\r\n" if "\r\n" in text else "\n"
had_final = text.endswith("\n")
lines = text.splitlines()
header = "[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected]"
header_at = None
for i, line in enumerate(lines):
    if line.startswith(header):
        rest = line[len(header):]
        if rest == "" or (rest.startswith(" ") and rest[1:].isdigit()):
            header_at = i
            break

def game_value(line):
    prefix = '"Game"="'
    if not line.startswith(prefix) or not line.endswith('"') or len(line) < len(prefix) + 1:
        return None
    return line[len(prefix):-1].replace("\\\\", "\\")

if header_at is None:
    if lines and lines[-1] == "":
        lines = lines[:-1]
    lines.append(header + " " + str(int(time.time())))
    lines.append('"Game"="%s"' % want)
else:
    end = header_at + 1
    value_at = None
    while end < len(lines) and not lines[end].startswith("["):
        if game_value(lines[end]) is not None:
            value_at = end
            break
        end += 1
    if value_at is None:
        lines.insert(end, '"Game"="%s"' % want)
    elif game_value(lines[value_at]) == want:
        print("unchanged")
        raise SystemExit(0)
    else:
        lines[value_at] = '"Game"="%s"' % want

body = nl.join(lines)
if had_final:
    body += nl
if encoding == "utf-16le":
    path.write_bytes(body.encode("utf-16le"))
else:
    path.write_bytes(body.encode("utf-8"))
print("change")
PY
)
  if [[ ${status} == change ]]; then
    printf 'game: set Game=%s\n' "${GTAC_GAME_VALUE}"
    gtac_reg_game=${GTAC_GAME_VALUE}
    return 0
  fi
  if [[ ${status} == unchanged ]]; then
    printf 'game already set: %s\n' "${GTAC_GAME_VALUE}"
    gtac_reg_game=${GTAC_GAME_VALUE}
    return 0
  fi
  printf 'game: apply returned %s\n' "${status}" >&2
  return 1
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
# The fourth argument is the working directory. The launcher must be
# started from its install directory or Wine reports it cannot open
# Launcher.xml.
gtac_run_proton() {
  local home=$1
  local prefix=$2
  local exe=$3
  local workdir=${4:-}
  local proton_dir rc
  ps_fixture=${fixture}
  ps_proton_arg=${proton_arg}
  ps_appid=${APP_ID}
  ps_workdir=${workdir}
  proton_dir=$(ps_select_proton "${home}") || return 1
  gtac_warn_prefix_mismatch "${proton_dir}"
  ps_build_launch "${home}" "${proton_dir}" "${prefix}" "${exe}" || return 1
  if [[ -n ${workdir} ]]; then
    printf 'launch cwd: %s\n' "${workdir}"
  fi
  ps_print_command
  if [[ ${dry_run} -eq 1 ]]; then
    printf 'dry-run: proton was not started\n'
    return 0
  fi
  ps_export_env
  set +e
  if [[ -n ${workdir} ]]; then
    (
      cd -- "${workdir}"
      "${ps_launch[@]}"
    )
    rc=$?
  else
    "${ps_launch[@]}"
    rc=$?
  fi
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
  local prefix launcher exe type report cache line manifest installed_version install_dir
  ps_fixture=${fixture}
  ps_prefer_dir=""
  ps_workdir=""
  printf 'client version label: %s\n' "${CLIENT_PAGE_VERSION}"
  printf 'official host: %s\n' "${ALLOWED_HOST}"
  printf 'opt-in flags are off unless requested: --no-fsync, --no-esync, --availablevidmem\n'
  printf 'display defaults: WAYLAND_DISPLAY=wayland-1 and DISPLAY=:0 are the 2026-12-14 SSH session, used only when those variables are unset. XDG_RUNTIME_DIR comes from id -u.\n'
  prefix=$(gtac_find_prefix "${home}")
  printf 'prefix: %s\n' "${prefix}"
  if [[ ${dry_run} -eq 0 && ! -d ${prefix} ]]; then
    mkdir -p -- "${prefix}"
    printf 'created prefix: %s\n' "${prefix}"
  fi
  if [[ ${dry_run} -eq 1 && ! -d ${prefix} ]]; then
    printf 'dry-run: prefix does not exist yet: %s\n' "${prefix}"
  fi
  gtac_print_game_exe "${home}"
  gtac_load_user_reg "${prefix}"
  gtac_prefer_prefix_proton "${home}" "${prefix}"
  printf 'The 2026-12-14 server-list launch did not write Launcher.xml. Game EXE Path is in pfx/user.reg.\n'

  manifest=""
  installed_version=""
  launcher=""
  install_dir=""
  if manifest=$(gtac_find_manifest "${prefix}"); then
    install_dir=$(dirname -- "${manifest}")
    printf 'install.manifest: %s\n' "${manifest}"
    printf 'install.manifest line 1: %s\n' "$(gtac_manifest_field "${manifest}" 1)"
    printf 'install.manifest version: %s\n' "$(gtac_manifest_field "${manifest}" 2)"
    if [[ -f ${install_dir}/Launcher.exe ]]; then
      launcher=${install_dir}/Launcher.exe
      printf 'launcher: %s\n' "${launcher}"
      report=$(python3 "$(ps_parser_py)" --file "${launcher}" || true)
      printf '%s\n' "${report}"
    else
      printf 'launcher: install.manifest present, Launcher.exe missing\n'
    fi
  else
    printf 'install.manifest: none\n'
    printf 'launcher: not installed\n'
  fi
  if [[ -n ${gtac_display_version} ]]; then
    installed_version=${gtac_display_version}
    printf 'installed version source: user.reg DisplayVersion\n'
  elif [[ -n ${manifest} ]]; then
    installed_version=$(gtac_manifest_field "${manifest}" 2)
    printf 'installed version source: install.manifest\n'
  else
    printf 'installed version source: none\n'
  fi
  if [[ -n ${installed_version} ]]; then
    printf 'installed version: %s\n' "${installed_version}"
  fi

  cache=$(ps_state_dir "${home}")/cache
  if [[ -n ${installed_version} && ${do_reinstall} -eq 0 ]]; then
    printf 'already installed\n'
    if [[ ${installed_version} != "${CLIENT_PAGE_VERSION}" ]]; then
      printf 'installed version %s differs from the downloads-page label %s\n' "${installed_version}" "${CLIENT_PAGE_VERSION}"
    fi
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
      if manifest=$(gtac_find_manifest "${prefix}"); then
        install_dir=$(dirname -- "${manifest}")
        installed_version=$(gtac_manifest_field "${manifest}" 2)
        printf 'install.manifest: %s\n' "${manifest}"
        printf 'installed version: %s\n' "${installed_version:-unknown}"
        if [[ -f ${install_dir}/Launcher.exe ]]; then
          launcher=${install_dir}/Launcher.exe
          printf 'launcher: %s\n' "${launcher}"
        else
          launcher=""
        fi
      else
        printf 'install.manifest was not found after the installer.\n'
        printf 'If /silent did not finish, run again with --gui and complete the window.\n'
        launcher=""
      fi
    fi
  fi

  gtac_set_game_exe "${home}" "${prefix}" || return 1
  gtac_set_game "${prefix}" || return 1

  if [[ ${do_launch} -eq 1 ]]; then
    if [[ -z ${launcher} || -z ${install_dir} ]]; then
      printf 'launch follows install when install.manifest and Launcher.exe are present\n'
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
    gtac_run_proton "${home}" "${prefix}" "${launcher}" "${install_dir}" || return 1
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
