#!/usr/bin/env bash
# Font and native-launcher fixtures. No Steam client and no real font file.
# fontconfig and cmake are stubbed. The real gtac-rp6-launcher CMakeLists.txt
# links OpenSSL, CURL, SDL2, and SDL2_ttf; this fixture does not compile that.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'fonts-launcher-ci: %s\n' "$1" >&2
  exit 1
}

build_fixture() {
  local fix=$1
  mkdir -p \
    "${fix}/bin" \
    "${fix}/fonts" \
    "${fix}/steam-root/steamapps/common/Proton 11.0 (ARM64)/files/lib/wine/i386-windows" \
    "${fix}/steam-root/steamapps/common/SteamLinuxRuntime_4-arm64" \
    "${fix}/steam-root/userdata/1000/config" \
    "${fix}/steam-root/gtaiv-1080/GTAIV" \
    "${fix}/steam-root/steamapps/compatdata/12210/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
  printf 'aarch64\n' >"${fix}/arch"
  printf '#!/bin/sh\nexit 0\n' >"${fix}/bin/gamescope"
  printf '#!/bin/sh\nexit 0\n' >"${fix}/bin/FEX"
  printf '#!/bin/sh\nexit 0\n' >"${fix}/bin/busctl"
  chmod +x "${fix}/bin/gamescope" "${fix}/bin/FEX" "${fix}/bin/busctl"
  printf '#!/bin/sh\nexit 0\n' >"${fix}/steam-root/steamapps/common/Proton 11.0 (ARM64)/proton"
  chmod +x "${fix}/steam-root/steamapps/common/Proton 11.0 (ARM64)/proton"
  : >"${fix}/steam-root/steamapps/common/Proton 11.0 (ARM64)/files/lib/wine/i386-windows/d3d9.dll"
  printf '#!/bin/sh\nexit 0\n' >"${fix}/steam-root/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point"
  chmod +x "${fix}/steam-root/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point"
  cat >"${fix}/libraryfolders.vdf" <<'EOF'
"libraryfolders"
{
  "0"
  {
    "path" "@FIXTURE@/steam-root"
    "apps"
    {
      "12210" "1"
    }
  }
}
EOF
  python3 - "${fix}" <<'PY'
import importlib.util
from pathlib import Path
import sys
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
fix = Path(sys.argv[1])
exe = fix / "steam-root/gtaiv-1080/GTAIV/GTAIV.exe"
exe.write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
launcher = fix / "steam-root/steamapps/compatdata/12210/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/Launcher.exe"
launcher.write_bytes(mod.build_pe("PE32", (1, 10, 2, 0)))
(launcher.parent / "install.manifest").write_text("ModLauncherInstaller 1\n1.10.2\n", encoding="utf-8")
PY
  local exe zpath escaped
  exe=${fix}/steam-root/gtaiv-1080/GTAIV/GTAIV.exe
  zpath=Z:${exe//\//\\}
  escaped=${zpath//\\/\\\\}
  cat >"${fix}/steam-root/steamapps/compatdata/12210/pfx/user.reg" <<EOF
WINE REGISTRY Version 2
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected] 1700000000
"Installation Directory"="C:\\\\users\\\\steamuser\\\\AppData\\\\Local\\\\Jack's Mini Network\\\\Grand Theft Auto Connected"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Uninstall\\\\GTAC] 1700000000
"DisplayVersion"="1.10.2"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Grand Theft Auto IV] 1700000000
"Game EXE Path"="${escaped}"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Mods\\\\Snow] 1700000000
"Enabled"=dword:00000000
EOF
  cat >"${fix}/bin/fc-list" <<EOF
#!/bin/sh
mode=\$(cat "${fix}/fc-mode")
dest="\${XDG_DATA_HOME:-\$HOME/.local/share}/fonts/gtac-launcher/DejaVuSans.ttf"
case "\$mode" in
  always)
    printf '%s\\n' 'DejaVu Sans Mono' 'DejaVu Sans'
    ;;
  dest)
    if [ -f "\$dest" ]; then
      printf '%s\\n' 'DejaVu Sans'
    fi
    ;;
  *)
    printf '%s\\n' 'Noto Sans CJK JP'
    ;;
esac
exit 0
EOF
  cat >"${fix}/bin/fc-cache" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${FC_CACHE_LOG:?}"
exit 0
EOF
  cat >"${fix}/bin/cmake" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${GTAC_CMAKE_LOG:?}"
if [ "$1" = "--build" ]; then
  mkdir -p "$2"
  printf 'stub-launcher\n' > "$2/gtac-rp6-launcher"
  chmod +x "$2/gtac-rp6-launcher"
fi
exit 0
EOF
  chmod +x "${fix}/bin/fc-list" "${fix}/bin/fc-cache" "${fix}/bin/cmake"
  printf 'never\n' >"${fix}/fc-mode"
}

run_case() {
  local home=$1
  shift
  HOME="${home}" \
    XDG_STATE_HOME="${home}/.local/state" \
    XDG_CONFIG_HOME="${home}/.config" \
    XDG_DATA_HOME="${home}/.local/share" \
    FC_CACHE_LOG="${home}/fc-cache.log" \
    GTAC_CMAKE_LOG="${home}/cmake.log" \
    GTAC_TOOLBOX_LOG="${home}/toolbox.log" \
    GTAC_TOOLBOX_MODE="${GTAC_TOOLBOX_MODE:-absent}" \
    PATH="${fix}/bin:${PATH}" \
    bash scripts/install-v1.sh --fixture "${fix}" "$@"
}

font_dest() {
  printf '%s\n' "$1/.local/share/fonts/gtac-launcher/DejaVuSans.ttf"
}

launcher_dest() {
  printf '%s\n' "$1/.local/share/gtac-retroid/gtac-rp6-launcher"
}

fix=$(mktemp -d)
build_fixture "${fix}"
printf 'not-a-font\n' >"${fix}/fonts/DejaVuSans.ttf"

# fc-list already shows DejaVu Sans, including beside DejaVu Sans Mono.
printf 'always\n' >"${fix}/fc-mode"
seen_home=$(mktemp -d)
: >"${seen_home}/fc-cache.log"
run_case "${seen_home}" >"${seen_home}/out.txt"
grep -F -q 'step fonts: unchanged' "${seen_home}/out.txt"
grep -F -q 'fonts: fc-list already shows DejaVu Sans' "${seen_home}/out.txt"
if [[ -e $(font_dest "${seen_home}") ]]; then
  fail "visible font was copied again"
fi
if [[ -s ${seen_home}/fc-cache.log ]]; then
  fail "visible font refreshed the cache"
fi

# A DejaVu file elsewhere is copied, then a second run changes nothing.
printf 'dest\n' >"${fix}/fc-mode"
copy_home=$(mktemp -d)
: >"${copy_home}/fc-cache.log"
run_case "${copy_home}" >"${copy_home}/first.txt"
grep -F -q 'step fonts: changed' "${copy_home}/first.txt"
grep -F -q 'fonts: copied' "${copy_home}/first.txt"
cmp -s "${fix}/fonts/DejaVuSans.ttf" "$(font_dest "${copy_home}")" || fail "copied font differs"
grep -F -q 'gtac-launcher' "${copy_home}/fc-cache.log"
run_case "${copy_home}" >"${copy_home}/second.txt"
grep -F -q 'step fonts: unchanged' "${copy_home}/second.txt"
[[ $(wc -l <"${copy_home}/fc-cache.log") -eq 1 ]] || fail "second run called fc-cache again"

# No DejaVu anywhere. The install still exits 0.
printf 'never\n' >"${fix}/fc-mode"
rm -f "${fix}/fonts/DejaVuSans.ttf"
none_home=$(mktemp -d)
: >"${none_home}/fc-cache.log"
set +e
run_case "${none_home}" >"${none_home}/out.txt"
none_rc=$?
set -e
[[ ${none_rc} -eq 0 ]] || fail "missing font exited ${none_rc}"
grep -F -q 'step fonts: skipped (DejaVu Sans was not found; the launcher can use Liberation Sans or Noto Sans CJK)' "${none_home}/out.txt"
if [[ -e $(font_dest "${none_home}") ]]; then
  fail "missing font still copied a file"
fi
if [[ -s ${none_home}/fc-cache.log ]]; then
  fail "missing font ran fc-cache"
fi

# Local source: the cmake stub stands in for the real SDL build.
src=$(mktemp -d)
cat >"${src}/CMakeLists.txt" <<'EOF'
cmake_minimum_required(VERSION 3.16)
project(gtac-rp6-launcher LANGUAGES NONE)
# Fixture stand-in. The real target links OpenSSL, CURL, SDL2, and SDL2_ttf.
EOF
build_home=$(mktemp -d)
: >"${build_home}/cmake.log"
GTAC_LAUNCHER_SRC="${src}" run_case "${build_home}" >"${build_home}/first.txt"
grep -F -q 'step native-launcher: changed' "${build_home}/first.txt"
grep -F -q 'Steam shortcut "GTA Connected (RP6 Launcher)" runs' "${build_home}/first.txt"
[[ -x $(launcher_dest "${build_home}") ]] || fail "launcher was not installed"
grep -F -q 'stub-launcher' "$(launcher_dest "${build_home}")"
grep -F -q -- '-DGTAC_BUILD_TESTS=OFF' "${build_home}/cmake.log"
installed=$(cat "$(launcher_dest "${build_home}")")
GTAC_LAUNCHER_SRC="${src}" run_case "${build_home}" >"${build_home}/second.txt"
grep -F -q 'step native-launcher: unchanged' "${build_home}/second.txt"
[[ $(cat "$(launcher_dest "${build_home}")") == "${installed}" ]] || fail "second build replaced an identical binary"

# An installed binary and no source is left alone.
bin_home=$(mktemp -d)
: >"${bin_home}/cmake.log"
mkdir -p -- "${bin_home}/.local/share/gtac-retroid"
install -m 0755 "${fix}/bin/busctl" "$(launcher_dest "${bin_home}")"
before=$(sha256sum -- "$(launcher_dest "${bin_home}")" | awk '{print $1}')
run_case "${bin_home}" >"${bin_home}/out.txt"
grep -F -q 'step native-launcher: unchanged' "${bin_home}/out.txt"
grep -F -q 'installed binary kept' "${bin_home}/out.txt"
[[ $(sha256sum -- "$(launcher_dest "${bin_home}")" | awk '{print $1}') == "${before}" ]] || fail "installed binary changed"
if [[ -s ${bin_home}/cmake.log ]]; then
  fail "no-source install ran cmake"
fi

# Neither source nor a binary.
empty_home=$(mktemp -d)
set +e
run_case "${empty_home}" >"${empty_home}/out.txt"
empty_rc=$?
set -e
[[ ${empty_rc} -eq 0 ]] || fail "missing launcher exited ${empty_rc}"
grep -F -q 'step native-launcher: skipped (no launcher source or installed binary; set GTAC_LAUNCHER_BIN to a built gtac-rp6-launcher, or GTAC_LAUNCHER_SRC to a local checkout)' "${empty_home}/out.txt"
if grep -F -q 'git clone' "${empty_home}/out.txt"; then
  fail "missing launcher tried to clone"
fi

# Dry-run writes neither the font nor a build.
printf 'not-a-font\n' >"${fix}/fonts/DejaVuSans.ttf"
printf 'dest\n' >"${fix}/fc-mode"
dry_home=$(mktemp -d)
: >"${dry_home}/fc-cache.log"
: >"${dry_home}/cmake.log"
dry_src=$(mktemp -d)
printf 'cmake_minimum_required(VERSION 3.16)\nproject(gtac-rp6-launcher LANGUAGES NONE)\n' >"${dry_src}/CMakeLists.txt"
GTAC_LAUNCHER_SRC="${dry_src}" run_case "${dry_home}" --dry-run >"${dry_home}/out.txt"
grep -F -q 'dry-run: would copy DejaVu Sans' "${dry_home}/out.txt"
grep -F -q 'dry-run: would build gtac-rp6-launcher' "${dry_home}/out.txt"
grep -F -q 'dry-run: Steam shortcut "GTA Connected (RP6 Launcher)" would run' "${dry_home}/out.txt"
grep -F -q 'dry-run: log file was not written' "${dry_home}/out.txt"
if [[ -e $(font_dest "${dry_home}") || -e $(launcher_dest "${dry_home}") || -e ${dry_src}/build ]]; then
  fail "dry-run wrote a font, binary, or build directory"
fi
if [[ -e ${dry_home}/.local/share/gtac-retroid/gtac-native.sh ]]; then
  fail "dry-run installed gtac-native.sh"
fi
if [[ -s ${dry_home}/fc-cache.log || -s ${dry_home}/cmake.log ]]; then
  fail "dry-run ran fc-cache or cmake"
fi

write_elf() {
  python3 - "$1" "$2" <<'PY'
import struct
import sys
path, marker = sys.argv[1:]
hdr = bytearray(64)
hdr[0:4] = b"\x7fELF"
hdr[4] = 2
hdr[5] = 1
hdr[6] = 1
struct.pack_into("<H", hdr, 16, 2)
struct.pack_into("<H", hdr, 18, 183)
struct.pack_into("<I", hdr, 20, 1)
hdr.extend(marker.encode())
open(path, "wb").write(hdr)
PY
  chmod +x "$1"
}

launcher_backups() {
  find "$1/.local/state/gtac-retroid/backup" -type f -name 'gtac-rp6-launcher-*' 2>/dev/null || true
}

# GTAC_LAUNCHER_BIN installs an aarch64 ELF, then a second run changes nothing.
elf_dir=$(mktemp -d)
write_elf "${elf_dir}/first" 'launcher-first'
write_elf "${elf_dir}/second" 'launcher-second'
bin_install_home=$(mktemp -d)
GTAC_LAUNCHER_BIN="${elf_dir}/first" run_case "${bin_install_home}" >"${bin_install_home}/first.txt"
grep -F -q 'step native-launcher: changed' "${bin_install_home}/first.txt"
cmp -s "${elf_dir}/first" "$(launcher_dest "${bin_install_home}")" || fail "GTAC_LAUNCHER_BIN was not installed"
if launcher_backups "${bin_install_home}" | grep -q .; then
  fail "first install backed up a binary that was not there"
fi
GTAC_LAUNCHER_BIN="${elf_dir}/first" run_case "${bin_install_home}" >"${bin_install_home}/second.txt"
grep -F -q 'step native-launcher: unchanged' "${bin_install_home}/second.txt"
if launcher_backups "${bin_install_home}" | grep -q .; then
  fail "second run backed up an identical binary"
fi
GTAC_LAUNCHER_BIN="${elf_dir}/second" run_case "${bin_install_home}" >"${bin_install_home}/replace.txt"
grep -F -q 'step native-launcher: changed' "${bin_install_home}/replace.txt"
cmp -s "${elf_dir}/second" "$(launcher_dest "${bin_install_home}")" || fail "replaced binary was not installed"
mapfile -t saved < <(launcher_backups "${bin_install_home}")
[[ ${#saved[@]} -eq 1 ]] || fail "expected one backup of the replaced binary"
cmp -s "${elf_dir}/first" "${saved[0]}" || fail "backup is not the previous binary"

# A non-ELF file and a missing path are skipped.
bad_home=$(mktemp -d)
printf '#!/bin/sh\nexit 0\n' >"${elf_dir}/not-elf"
chmod +x "${elf_dir}/not-elf"
GTAC_LAUNCHER_BIN="${elf_dir}/not-elf" run_case "${bad_home}" >"${bad_home}/out.txt"
grep -F -q 'step native-launcher: skipped (GTAC_LAUNCHER_BIN is not an executable aarch64 ELF:' "${bad_home}/out.txt"
if [[ -e $(launcher_dest "${bad_home}") ]]; then
  fail "non-ELF launcher was installed"
fi
miss_bin_home=$(mktemp -d)
GTAC_LAUNCHER_BIN="${elf_dir}/missing-launcher" run_case "${miss_bin_home}" >"${miss_bin_home}/out.txt"
grep -F -q 'step native-launcher: skipped (GTAC_LAUNCHER_BIN is missing:' "${miss_bin_home}/out.txt"

# Host cmake is absent. The stubbed toolbox command builds in gtac-launcher-build.
cat >"${fix}/bin/toolbox" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${GTAC_TOOLBOX_LOG:?}"
if [ "$1" = "list" ]; then
  if [ "${GTAC_TOOLBOX_MODE:-absent}" = "present" ]; then
    printf '%s\n' 'CONTAINER ID  CONTAINER NAME  CREATED  STATUS  IMAGE NAME'
    printf '%s\n' '0123456789ab  gtac-launcher-build  2 hours ago  exited  registry.fedoraproject.org/fedora-toolbox:42'
  fi
  exit 0
fi
if [ "$1" = "run" ] && [ "$2" = "-c" ] && [ "$3" = "gtac-launcher-build" ] && [ "$4" = "cmake" ]; then
  shift 4
  if [ "$1" = "--build" ]; then
    mkdir -p "$2"
    printf 'toolbox-launcher\n' > "$2/gtac-rp6-launcher"
    chmod +x "$2/gtac-rp6-launcher"
  fi
  exit 0
fi
printf 'unexpected toolbox: %s\n' "$*" >&2
exit 1
EOF
chmod +x "${fix}/bin/toolbox"
mv "${fix}/bin/cmake" "${fix}/bin/cmake.host"
tool_src=$(mktemp -d)
printf 'cmake_minimum_required(VERSION 3.16)\nproject(gtac-rp6-launcher LANGUAGES NONE)\n' >"${tool_src}/CMakeLists.txt"
tool_home=$(mktemp -d)
: >"${tool_home}/toolbox.log"
GTAC_TOOLBOX_MODE=present GTAC_LAUNCHER_SRC="${tool_src}" run_case "${tool_home}" >"${tool_home}/out.txt"
grep -F -q 'step native-launcher: changed' "${tool_home}/out.txt"
grep -F -q 'building in toolbox container gtac-launcher-build' "${tool_home}/out.txt"
grep -F -q 'run -c gtac-launcher-build cmake' "${tool_home}/toolbox.log"
grep -F -q 'toolbox-launcher' "$(launcher_dest "${tool_home}")"
if grep -F -q 'create' "${tool_home}/toolbox.log"; then
  fail "toolbox fallback created a container"
fi
absent_home=$(mktemp -d)
: >"${absent_home}/toolbox.log"
GTAC_TOOLBOX_MODE=absent GTAC_LAUNCHER_SRC="${tool_src}" run_case "${absent_home}" >"${absent_home}/out.txt"
grep -F -q 'step native-launcher: skipped (cmake is not available and toolbox container gtac-launcher-build was not found; set GTAC_LAUNCHER_BIN' "${absent_home}/out.txt"
if grep -F -q 'run -c' "${absent_home}/toolbox.log"; then
  fail "missing container still ran a build"
fi
# A stopped container is listed with STATUS exited. Dry-run lists it and does not run it.
dry_tool_home=$(mktemp -d)
: >"${dry_tool_home}/toolbox.log"
GTAC_TOOLBOX_MODE=present GTAC_LAUNCHER_SRC="${tool_src}" run_case "${dry_tool_home}" --dry-run >"${dry_tool_home}/out.txt"
grep -F -q 'would build' "${dry_tool_home}/out.txt"
grep -F -q 'list --containers' "${dry_tool_home}/toolbox.log"
if grep -F -q 'run -c' "${dry_tool_home}/toolbox.log"; then
  fail "dry-run started the toolbox container"
fi
if [[ -e $(launcher_dest "${dry_tool_home}") ]]; then
  fail "dry-run toolbox build wrote a binary"
fi
mv "${fix}/bin/cmake.host" "${fix}/bin/cmake"

# Dry-run of GTAC_LAUNCHER_BIN writes nothing.
dry_bin_home=$(mktemp -d)
GTAC_LAUNCHER_BIN="${elf_dir}/first" run_case "${dry_bin_home}" --dry-run >"${dry_bin_home}/out.txt"
grep -F -q 'dry-run: would install gtac-rp6-launcher' "${dry_bin_home}/out.txt"
if [[ -e $(launcher_dest "${dry_bin_home}") ]]; then
  fail "dry-run installed GTAC_LAUNCHER_BIN"
fi
if launcher_backups "${dry_bin_home}" | grep -q .; then
  fail "dry-run backed up a launcher"
fi

# Known build outputs: pr7 wins, an installed binary is left alone, and a miss skips.
known_home=$(mktemp -d)
pr7=${known_home}/.cache/gtac-retroid-test/launcher-src-pr7/build
old=${known_home}/.cache/gtac-retroid-test/launcher-src/build
other=${known_home}/.cache/gtac-retroid-test/other/build
mkdir -p "${pr7}" "${old}" "${other}"
write_elf "${pr7}/gtac-rp6-launcher" 'known-pr7'
write_elf "${old}/gtac-rp6-launcher" 'known-old'
write_elf "${other}/gtac-rp6-launcher" 'known-other'
run_case "${known_home}" >"${known_home}/first.txt"
grep -F -q 'step native-launcher: changed' "${known_home}/first.txt"
grep -F -q "native-launcher: using built binary ${pr7}/gtac-rp6-launcher" "${known_home}/first.txt"
cmp -s "${pr7}/gtac-rp6-launcher" "$(launcher_dest "${known_home}")" || fail "known path did not install the pr7 build"
if grep -F -q 'known-old' "$(launcher_dest "${known_home}")"; then
  fail "older known build was installed"
fi
run_case "${known_home}" >"${known_home}/second.txt"
grep -F -q 'step native-launcher: unchanged' "${known_home}/second.txt"
grep -F -q 'installed binary kept' "${known_home}/second.txt"
cmp -s "${pr7}/gtac-rp6-launcher" "$(launcher_dest "${known_home}")" || fail "second run replaced the known binary"

kept_home=$(mktemp -d)
mkdir -p -- "${kept_home}/.local/share/gtac-retroid" \
  "${kept_home}/.cache/gtac-retroid-test/launcher-src-pr7/build"
write_elf "${kept_home}/.cache/gtac-retroid-test/launcher-src-pr7/build/gtac-rp6-launcher" 'known-should-not-replace'
printf 'already-installed\n' >"$(launcher_dest "${kept_home}")"
chmod +x "$(launcher_dest "${kept_home}")"
run_case "${kept_home}" >"${kept_home}/out.txt"
grep -F -q 'step native-launcher: unchanged' "${kept_home}/out.txt"
grep -F -q 'installed binary kept' "${kept_home}/out.txt"
grep -F -q 'already-installed' "$(launcher_dest "${kept_home}")"

# pr7 is present but not an ELF, so the older build is used.
skip_pr7=$(mktemp -d)
mkdir -p "${skip_pr7}/.cache/gtac-retroid-test/launcher-src-pr7/build" \
  "${skip_pr7}/.cache/gtac-retroid-test/launcher-src/build"
printf 'not-elf\n' >"${skip_pr7}/.cache/gtac-retroid-test/launcher-src-pr7/build/gtac-rp6-launcher"
chmod +x "${skip_pr7}/.cache/gtac-retroid-test/launcher-src-pr7/build/gtac-rp6-launcher"
write_elf "${skip_pr7}/.cache/gtac-retroid-test/launcher-src/build/gtac-rp6-launcher" 'known-fallback'
run_case "${skip_pr7}" >"${skip_pr7}/out.txt"
grep -F -q 'launcher-src/build/gtac-rp6-launcher' "${skip_pr7}/out.txt"
cmp -s "${skip_pr7}/.cache/gtac-retroid-test/launcher-src/build/gtac-rp6-launcher" "$(launcher_dest "${skip_pr7}")" || fail "older known build was not used"

none_known=$(mktemp -d)
mkdir -p "${none_known}/.cache/gtac-retroid-test/launcher-src-pr7/build" \
  "${none_known}/.cache/gtac-retroid-test/launcher-src/build"
run_case "${none_known}" >"${none_known}/out.txt"
grep -F -q 'step native-launcher: skipped (no launcher source or installed binary; set GTAC_LAUNCHER_BIN' "${none_known}/out.txt"
if [[ -e $(launcher_dest "${none_known}") ]]; then
  fail "missing known builds still installed a launcher"
fi

dry_known=$(mktemp -d)
mkdir -p "${dry_known}/.cache/gtac-retroid-test/launcher-src-pr7/build"
write_elf "${dry_known}/.cache/gtac-retroid-test/launcher-src-pr7/build/gtac-rp6-launcher" 'known-dry'
run_case "${dry_known}" --dry-run >"${dry_known}/out.txt"
grep -F -q 'dry-run: would install gtac-rp6-launcher' "${dry_known}/out.txt"
grep -F -q 'using built binary' "${dry_known}/out.txt"
if [[ -e $(launcher_dest "${dry_known}") ]]; then
  fail "dry-run installed a known build"
fi

echo fonts-launcher-ok
