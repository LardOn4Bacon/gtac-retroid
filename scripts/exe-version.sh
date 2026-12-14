#!/usr/bin/env bash
# Read-only check for an installed GTAIV.exe.
#
# Reads Steam libraryfolders.vdf only, then the executable's PE version
# resource. Wine is not used. The parser is Python 3's standard library,
# which Fedora ships. The program is embedded below so
# `curl .../exe-version.sh | bash` does not need a second file.
# scripts/exe_version.py is the same program, and the fixture test checks
# that the embedded copy matches it.
#
# Looks for app 12210 and both layouts named in PLATFORM.md:
#   steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe
#   steamapps/common/Grand Theft Auto IV/GTAIV/Retail/GTAIV.exe
# A GTAIV.exe under steamapps/content/app_12210 is reported too.
# If none of those files exist, the script prints "not installed" and exits 0.
#
# It does not read config.vdf, loginusers.vdf, registry.vdf, ssfn* files,
# or userdata/. The only file it writes is a timestamped log under $HOME.
#
# --fixture DIR reads DIR/libraryfolders.vdf. Paths in that file may contain
# @FIXTURE@, which is replaced with DIR.
#
# Device behavior of this script: untested on device. The game is not
# installed on the Pocket 6 yet.

set -uo pipefail

fixture=""
tmp_files=()

usage() {
  cat <<'EOF'
usage: exe-version.sh [--fixture DIR]

Read-only. Prints the PE machine type and file version of each GTAIV.exe in
a Steam library that lists app 12210. Prints "not installed" and exits 0
when the executable is absent. Writes
$HOME/gtac-retroid-exe-<utc>-<pid>.log and prints that path last.

The PE parser is Python 3's standard library. Wine is not required.

--fixture DIR   Read DIR/libraryfolders.vdf instead of the live Steam libraries.
--help          Show this help.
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

python_program() {
  cat <<'PY'
"""Read-only GTA IV executable check. Python 3 standard library only."""

import os
import re
import struct
import sys

APP_ID = "12210"
RELATIVE_PATHS = (
    (
        "complete-edition",
        os.path.join(
            "steamapps",
            "common",
            "Grand Theft Auto IV",
            "GTAIV",
            "GTAIV.exe",
        ),
    ),
    (
        "retail",
        os.path.join(
            "steamapps",
            "common",
            "Grand Theft Auto IV",
            "GTAIV",
            "Retail",
            "GTAIV.exe",
        ),
    ),
)


def tokenize(text):
    pattern = re.compile(r'"((?:\\.|[^"\\])*)"|[{}]')
    tokens = []
    for match in pattern.finditer(text):
        raw = match.group(0)
        if raw in "{}":
            tokens.append(raw)
            continue
        value = match.group(1).replace(r"\\", "\\").replace(r"\"", '"')
        tokens.append(value)
    return tokens


def parse_value(tokens, index):
    if index >= len(tokens):
        raise ValueError("truncated libraryfolders.vdf")
    token = tokens[index]
    if token != "{":
        return token, index + 1
    obj = {}
    index += 1
    while index < len(tokens) and tokens[index] != "}":
        key = tokens[index]
        index += 1
        value, index = parse_value(tokens, index)
        obj[key] = value
    if index >= len(tokens) or tokens[index] != "}":
        raise ValueError("unclosed libraryfolders.vdf block")
    return obj, index + 1


def library_entries(text, substitute):
    tokens = tokenize(text)
    if not tokens or tokens[0] == "{":
        raise ValueError("libraryfolders.vdf has no root key")
    root, _ = parse_value(tokens, 1)
    if not isinstance(root, dict):
        raise ValueError("libraryfolders.vdf root is not an object")
    entries = []
    for entry in root.values():
        if not isinstance(entry, dict):
            continue
        path = entry.get("path")
        apps = entry.get("apps")
        if not isinstance(path, str):
            continue
        if substitute:
            path = path.replace("@FIXTURE@", substitute)
        if not isinstance(apps, dict):
            apps = {}
        entries.append((path, apps))
    return entries


def libraries_with_app(text, app_id, substitute):
    found = []
    for path, apps in library_entries(text, substitute):
        if app_id in apps:
            found.append(path)
    return found


def layout_for(path):
    parts = path.split(os.sep)
    if "Retail" in parts:
        return "retail"
    return "complete-edition"


def candidate_exes(library):
    found = []
    seen = set()
    for layout, relative in RELATIVE_PATHS:
        full = os.path.join(library, relative)
        if os.path.isfile(full):
            key = os.path.realpath(full)
            if key not in seen:
                seen.add(key)
                found.append((layout, full))
    common = os.path.join(library, "steamapps", "common")
    depot = os.path.join(library, "steamapps", "content", "app_12210")
    for root in (common, depot):
        if not os.path.isdir(root):
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            relative = os.path.relpath(dirpath, root)
            depth = 0 if relative == "." else relative.count(os.sep) + 1
            if depth >= 6:
                dirnames[:] = []
            dirnames[:] = [name for name in dirnames if name not in ("config", "userdata")]
            if "GTAIV.exe" not in filenames:
                continue
            full = os.path.join(dirpath, "GTAIV.exe")
            normalized = full.replace("\\", "/")
            if "/config/" in normalized or normalized.endswith(".vdf"):
                continue
            key = os.path.realpath(full)
            if key in seen:
                continue
            seen.add(key)
            found.append((layout_for(full), full))
    found.sort(key=lambda item: (0 if item[0] == "complete-edition" else 1, item[1]))
    return found


def rva_to_offset(sections, rva):
    for virtual, raw, raw_size, virtual_size in sections:
        span = max(raw_size, virtual_size)
        if virtual <= rva < virtual + span:
            return raw + (rva - virtual)
    raise ValueError("resource RVA is outside the section table")


def iter_resources(data, base, offset, level):
    if offset + 16 > len(data) - base:
        return
    named, ident = struct.unpack_from("<HH", data, base + offset + 12)
    count = named + ident
    entry = base + offset + 16
    for index in range(count):
        pos = entry + index * 8
        name_or_id, child = struct.unpack_from("<II", data, pos)
        is_dir = child & 0x80000000
        child_off = child & 0x7FFFFFFF
        is_name = name_or_id & 0x80000000
        entry_id = None if is_name else name_or_id
        if level == 0 and entry_id != 16:
            continue
        if is_dir:
            yield from iter_resources(data, base, child_off, level + 1)
        else:
            data_rva, size = struct.unpack_from("<II", data, base + child_off)
            yield data_rva, size


def file_version_from_blob(data, offset, size):
    if size < 6 or offset + size > len(data):
        raise ValueError("version resource is truncated")
    value_length, _value_type = struct.unpack_from("<HH", data, offset + 2)
    key_start = offset + 6
    key = "VS_VERSION_INFO\0".encode("utf-16le")
    if data[key_start : key_start + len(key)] != key:
        raise ValueError("version resource key is not VS_VERSION_INFO")
    value_at = key_start + len(key)
    if value_at % 4:
        value_at += 4 - (value_at % 4)
    if value_length < 52 or value_at + 16 > len(data):
        raise ValueError("fixed file info is truncated")
    signature = struct.unpack_from("<I", data, value_at)[0]
    if signature != 0xFEEF04BD:
        raise ValueError("VS_FIXEDFILEINFO signature is missing")
    major_minor, patch_build = struct.unpack_from("<II", data, value_at + 8)
    major = (major_minor >> 16) & 0xFFFF
    minor = major_minor & 0xFFFF
    patch = (patch_build >> 16) & 0xFFFF
    build = patch_build & 0xFFFF
    return "%d.%d.%d.%d" % (major, minor, patch, build)


def parse_pe(path):
    with open(path, "rb") as handle:
        data = handle.read()
    if len(data) < 0x40 or data[:2] != b"MZ":
        raise ValueError("not a PE file")
    e_lfanew = struct.unpack_from("<I", data, 0x3C)[0]
    if e_lfanew + 24 > len(data) or data[e_lfanew : e_lfanew + 4] != b"PE\x00\x00":
        raise ValueError("PE signature is missing")
    coff = e_lfanew + 4
    machine, sections, _timestamp, _symptr, _symbols, opt_size, _chars = struct.unpack_from(
        "<HHIIIHH", data, coff
    )
    optional = coff + 20
    if optional + opt_size > len(data):
        raise ValueError("optional header is truncated")
    magic = struct.unpack_from("<H", data, optional)[0]
    if magic == 0x10B:
        kind = "PE32"
        directory_at = optional + 96
    elif magic == 0x20B:
        kind = "PE32+"
        directory_at = optional + 112
    else:
        raise ValueError("optional header magic is not PE32 or PE32+")
    if machine == 0x014C:
        kind = "PE32"
    elif machine == 0x8664:
        kind = "PE32+"
    number_of_directories = struct.unpack_from("<I", data, directory_at - 4)[0]
    version = None
    if number_of_directories >= 3:
        resource_rva, resource_size = struct.unpack_from("<II", data, directory_at + 16)
        section_at = optional + opt_size
        parsed_sections = []
        for index in range(sections):
            header = section_at + index * 40
            _name, virtual_size, virtual, raw_size, raw = struct.unpack_from("<8sIIII", data, header)
            parsed_sections.append((virtual, raw, raw_size, virtual_size))
        if resource_rva and resource_size:
            base = rva_to_offset(parsed_sections, resource_rva)
            for data_rva, size in iter_resources(data, base, 0, 0):
                blob = rva_to_offset(parsed_sections, data_rva)
                version = file_version_from_blob(data, blob, size)
                break
    return kind, version


def report_many(texts, substitute):
    rows = []
    seen = set()
    for text in texts:
        for library in libraries_with_app(text, APP_ID, substitute):
            for layout, path in candidate_exes(library):
                key = os.path.realpath(path)
                if key in seen:
                    continue
                seen.add(key)
                rows.append((layout, path))
    rows.sort(key=lambda item: (0 if item[0] == "complete-edition" else 1, item[1]))
    if not rows:
        sys.stdout.write("not installed\n")
        return 0
    status = 0
    for layout, path in rows:
        sys.stdout.write("path: %s\n" % path)
        sys.stdout.write("layout: %s\n" % layout)
        try:
            kind, version = parse_pe(path)
        except (OSError, ValueError) as error:
            sys.stdout.write("error: %s\n" % error)
            status = 1
            continue
        sys.stdout.write("machine: %s\n" % kind)
        if version is None:
            sys.stdout.write("file version: unknown\n")
        else:
            sys.stdout.write("file version: %s\n" % version)
        sys.stdout.write("\n")
    return status


def build_version_blob(major, minor, patch, build):
    key = "VS_VERSION_INFO\0".encode("utf-16le")
    prefix = struct.pack("<HHH", 0, 52, 0) + key
    if len(prefix) % 4:
        prefix += b"\x00" * (4 - (len(prefix) % 4))
    fixed = struct.pack(
        "<IIIIIIIIIIIII",
        0xFEEF04BD,
        0x00010000,
        (major << 16) | minor,
        (patch << 16) | build,
        (major << 16) | minor,
        (patch << 16) | build,
        0x3F,
        0,
        0x00040004,
        1,
        0,
        0,
        0,
    )
    blob = prefix + fixed
    return struct.pack("<H", len(blob)) + blob[2:]


def build_pe(kind, version):
    major, minor, patch, build = version
    blob = build_version_blob(major, minor, patch, build)
    blob_at = 128
    resource = bytearray(blob_at + len(blob))

    def directory(at, id_count):
        struct.pack_into("<IIHHHH", resource, at, 0, 0, 0, 0, 0, id_count)

    def entry(at, entry_id, offset, is_dir):
        flag = 0x80000000 if is_dir else 0
        struct.pack_into("<II", resource, at, entry_id, flag | offset)

    directory(0, 1)
    entry(16, 16, 24, True)
    directory(24, 1)
    entry(40, 1, 48, True)
    directory(48, 1)
    entry(64, 0x0409, 72, False)
    resource_rva = 0x2000
    struct.pack_into("<IIII", resource, 72, resource_rva + blob_at, len(blob), 0, 0)
    resource[blob_at:] = blob

    if kind == "PE32":
        machine = 0x014C
        magic = 0x10B
        optional_size = 224
        characteristics = 0x0102
    elif kind == "PE32+":
        machine = 0x8664
        magic = 0x20B
        optional_size = 240
        characteristics = 0x0022
    else:
        raise ValueError(kind)

    e_lfanew = 0x80
    dos = bytearray(e_lfanew)
    dos[0:2] = b"MZ"
    struct.pack_into("<I", dos, 0x3C, e_lfanew)
    pe = bytearray(4 + 20 + optional_size + 40)
    pe[0:4] = b"PE\x00\x00"
    struct.pack_into("<HHIIIHH", pe, 4, machine, 1, 0, 0, 0, optional_size, characteristics)
    cursor = 24
    struct.pack_into("<HBB", pe, cursor, magic, 0, 0)
    cursor += 4
    struct.pack_into("<III", pe, cursor, 0, len(blob), 0)
    cursor += 12
    struct.pack_into("<I", pe, cursor, 0)
    cursor += 4
    struct.pack_into("<I", pe, cursor, 0x1000)
    cursor += 4
    if kind == "PE32":
        struct.pack_into("<I", pe, cursor, 0x2000)
        cursor += 4
        struct.pack_into("<I", pe, cursor, 0x00400000)
        cursor += 4
    else:
        struct.pack_into("<Q", pe, cursor, 0x140000000)
        cursor += 8
    struct.pack_into("<IIHHHHHH", pe, cursor, 0x1000, 0x200, 4, 0, 0, 0, 4, 0)
    cursor += 20
    struct.pack_into("<I", pe, cursor, 0)
    cursor += 4
    struct.pack_into("<II", pe, cursor, 0x3000, 0x200)
    cursor += 8
    struct.pack_into("<IHH", pe, cursor, 0, 3, 0)
    cursor += 8
    if kind == "PE32":
        struct.pack_into("<IIII", pe, cursor, 0x100000, 0x1000, 0x100000, 0x1000)
        cursor += 16
    else:
        struct.pack_into("<QQQQ", pe, cursor, 0x100000, 0x1000, 0x100000, 0x1000)
        cursor += 32
    struct.pack_into("<II", pe, cursor, 0, 16)
    cursor += 8
    struct.pack_into("<II", pe, cursor + 16, resource_rva, len(resource))
    section = 24 + optional_size
    pe[section : section + 8] = b".rsrc\x00\x00\x00"
    struct.pack_into("<IIIIII", pe, section + 8, len(resource), resource_rva, 0x200, 0x200, 0, 0)
    struct.pack_into("<I", pe, section + 36, 0x40000040)
    raw = bytes(dos) + bytes(pe)
    if len(raw) > 0x200:
        raise RuntimeError("headers exceed file alignment")
    raw = raw + bytes(0x200 - len(raw)) + bytes(resource) + bytes(0x200 - len(resource))
    return raw


def report_file(path):
    try:
        kind, version = parse_pe(path)
    except (OSError, ValueError) as error:
        sys.stdout.write("path: %s\n" % path)
        sys.stdout.write("error: %s\n" % error)
        return 1
    sys.stdout.write("path: %s\n" % path)
    sys.stdout.write("machine: %s\n" % kind)
    if version is None:
        sys.stdout.write("file version: unknown\n")
    else:
        sys.stdout.write("file version: %s\n" % version)
    return 0


def main(argv):
    substitute = ""
    args = argv[1:]
    mode = "libraries"
    if args and args[0] == "--file":
        if len(args) != 2:
            sys.stdout.write("error: --file needs one path\n")
            return 2
        return report_file(args[1])
    if args and args[0] == "--list-libraries":
        mode = "list"
        args = args[1:]
    if args and args[0] == "--substitute":
        if len(args) < 2:
            sys.stdout.write("error: --substitute needs a directory\n")
            return 2
        substitute = args[1]
        args = args[2:]
    texts = []
    for vdf_path in args:
        try:
            with open(vdf_path, "r", encoding="utf-8") as handle:
                texts.append(handle.read())
        except OSError:
            continue
    if mode == "list":
        seen = set()
        try:
            for text in texts:
                for path, _apps in library_entries(text, substitute):
                    if path in seen:
                        continue
                    seen.add(path)
                    sys.stdout.write("%s\n" % path)
        except ValueError as error:
            sys.stdout.write("error: %s\n" % error)
            return 1
        return 0
    if not texts:
        sys.stdout.write("not installed\n")
        return 0
    try:
        return report_many(texts, substitute)
    except ValueError as error:
        sys.stdout.write("error: %s\n" % error)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PY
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
          printf 'exe-version.sh: --fixture needs a directory\n' >&2
          exit 2
        fi
        fixture=$2
        shift 2
        ;;
      *)
        printf 'exe-version.sh: unknown argument: %s\n' "$1" >&2
        exit 2
        ;;
    esac
  done
  if [[ -n ${fixture} && ! -d ${fixture} ]]; then
    printf 'exe-version.sh: fixture directory not found: %s\n' "${fixture}" >&2
    exit 2
  fi
}

collect_vdfs() {
  local home=$1
  local path
  local -a candidates=()
  if [[ -n ${fixture} ]]; then
    printf '%s\n' "${fixture}/libraryfolders.vdf"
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

run_check() {
  local home py rc
  local -a vdfs=()
  printf 'gtac-retroid exe version\n'
  printf 'utc: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'parser: python3 standard library, PE version resource, no Wine\n'
  printf 'app: 12210\n'
  if [[ -n ${fixture} ]]; then
    printf 'source: fixture %s\n' "${fixture}"
    home=""
  else
    printf 'source: live\n'
    home=$(running_home || true)
  fi
  printf '%s\n' 'Steam login and config files are left unread. libraryfolders.vdf is the only Steam file opened.'
  printf '\n===== GTAIV.exe =====\n'
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'missing command: python3\n'
    return 1
  fi
  if [[ -n ${home} || -n ${fixture} ]]; then
    mapfile -t vdfs < <(collect_vdfs "${home}")
  fi
  py=$(mktemp)
  tmp_files+=("${py}")
  python_program >"${py}"
  if [[ -n ${fixture} ]]; then
    python3 "${py}" --substitute "${fixture}" ${vdfs[@]+"${vdfs[@]}"} </dev/null
  else
    python3 "${py}" ${vdfs[@]+"${vdfs[@]}"} </dev/null
  fi
  rc=$?
  return "${rc}"
}

main() {
  local log_home stamp log rc status
  parse_args "$@"
  umask 077
  log_home=$(running_home) || {
    printf 'exe-version.sh: cannot resolve the home directory for the log\n' >&2
    exit 1
  }
  if [[ ! -d ${log_home} || ! -w ${log_home} ]]; then
    printf 'exe-version.sh: home directory is not writable: %s\n' "${log_home}" >&2
    exit 1
  fi
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  log="${log_home}/gtac-retroid-exe-${stamp}-$$.log"
  {
    trap cleanup EXIT
    run_check
    rc=$?
    printf 'log file: %s\n' "${log}"
    exit "${rc}"
  } 2>&1 | tee -- "${log}"
  status=${PIPESTATUS[0]}
  exit "${status}"
}

main "$@"
