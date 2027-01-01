#!/usr/bin/env bash
# Fixture runs for scripts/install-v1.sh. No Steam client and no game download.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'install-v1-ci: %s\n' "$1" >&2
  exit 1
}

payload_sums() {
  local home=$1
  local share=$home/.local/share/gtac-retroid
  local server=$home/.config/gtac-retroid/server
  local vdf=$2
  sha256sum \
    "$share/gtac-launch.sh" \
    "$share/gtac-connect.sh" \
    "$share/gtac-native.sh" \
    "$share/gtac-session.sh" \
    "$share/gtac-controller.sh" \
    "$share/controller/gtac-gta4.yaml" \
    "$server" \
    "$vdf" | sha256sum
}

build_fixture() {
  local fix=$1
  local with_exe=$2
  mkdir -p \
    "${fix}/bin" \
    "${fix}/steam-root/steamapps/common/Proton 11.0 (ARM64)/files/lib/wine/i386-windows" \
    "${fix}/steam-root/steamapps/common/SteamLinuxRuntime_4-arm64" \
    "${fix}/steam-root/userdata/1000/config" \
    "${fix}/steam-root/gtaiv-1080/GTAIV" \
    "${fix}/steam-root/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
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
  python3 - "${fix}" "${with_exe}" <<'PY'
import importlib.util
import sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
fix = Path(sys.argv[1])
if sys.argv[2] == "yes":
    exe = fix / "steam-root/gtaiv-1080/GTAIV/GTAIV.exe"
    exe.write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
launcher = fix / "steam-root/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/Launcher.exe"
launcher.write_bytes(mod.build_pe("PE32", (1, 10, 2, 0)))
manifest = launcher.parent / "install.manifest"
manifest.write_text("ModLauncherInstaller 1\n1.10.2\n", encoding="utf-8")
PY
  if [[ ${with_exe} == yes ]]; then
    local exe zpath escaped
    exe=${fix}/steam-root/gtaiv-1080/GTAIV/GTAIV.exe
    zpath=Z:${exe//\//\\}
    escaped=${zpath//\\/\\\\}
    cat >"${fix}/steam-root/gtac/prefix/pfx/user.reg" <<EOF
WINE REGISTRY Version 2
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected] 1700000000
"Installation Directory"="C:\\\\users\\\\steamuser\\\\AppData\\\\Local\\\\Jack's Mini Network\\\\Grand Theft Auto Connected"
"Game"="gta:iv"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Uninstall\\\\GTAC] 1700000000
"DisplayVersion"="1.10.2"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Grand Theft Auto IV] 1700000000
"Game EXE Path"="${escaped}"
EOF
  fi
}

run_v1() {
  local home=$1
  local fix=$2
  shift 2
  HOME="${home}" \
    XDG_STATE_HOME="${home}/.local/state" \
    XDG_CONFIG_HOME="${home}/.config" \
    XDG_DATA_HOME="${home}/.local/share" \
    PATH="${fix}/bin:${PATH}" \
    bash scripts/install-v1.sh --fixture "${fix}" "$@"
}

fix=$(mktemp -d)
home=$(mktemp -d)
build_fixture "${fix}" yes

run_v1 "${home}" "${fix}" --dry-run >"${home}/dry.txt"
grep -F -q 'step preflight: unchanged' "${home}/dry.txt"
grep -F -q 'step exe: unchanged' "${home}/dry.txt"
grep -F -q 'dry-run: would install' "${home}/dry.txt"
grep -F -q 'dry-run: Steam shortcut "GTA Connected (RP6 Launcher)" would run' "${home}/dry.txt"
grep -F -q 'dry-run: log file was not written' "${home}/dry.txt"
grep -F -q 'fex:' "${home}/dry.txt"
grep -F -q 'dxvk:' "${home}/dry.txt"
grep -F -q 'inputplumber:' "${home}/dry.txt"
grep -F -q 'step fonts: skipped (DejaVu Sans was not found' "${home}/dry.txt"
grep -F -q 'step native-launcher: skipped (no launcher source or installed binary; set GTAC_LAUNCHER_BIN' "${home}/dry.txt"
grep -F -q "prefix: ${fix}/steam-root/gtac/prefix" "${home}/dry.txt"
if grep -F -q 'compatdata/12210' "${home}/dry.txt"; then
  fail "dry-run default prefix still contains compatdata/12210"
fi
if [[ -e ${home}/.local/share/gtac-retroid || -e ${home}/.config/gtac-retroid/server ]]; then
  fail "dry-run wrote an install file"
fi
if find "${home}/.local/state" -name 'install-v1-*.log' 2>/dev/null | grep -q .; then
  fail "dry-run wrote the v1 log"
fi
cfg=${fix}/steam-root/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Rockstar\ Games/GTA\ IV/Settings/SETTINGS.CFG
reg=${fix}/steam-root/gtac/prefix/pfx/user.reg
if [[ -e ${cfg} ]]; then
  fail "dry-run wrote SETTINGS.CFG"
fi
if grep -F -q 'Mods\\Snow' "${reg}"; then
  fail "dry-run wrote the Snow key"
fi

run_v1 "${home}" "${fix}" >"${home}/first.txt"
grep -F -q 'step controller: changed' "${home}/first.txt"
grep -F -q 'step connect: changed' "${home}/first.txt"
grep -F -q 'step shortcuts: changed' "${home}/first.txt"
grep -F -q 'step server: changed' "${home}/first.txt"
grep -F -q 'step client: unchanged' "${home}/first.txt"
grep -F -q 'step settings: changed' "${home}/first.txt"
grep -F -q 'step snow: changed' "${home}/first.txt"
[[ $(sha256sum -- "${cfg}" | awk '{print $1}') == 25b36ab149dfb93f9b9516e9fc722ceaf47f2583577c66c8e92f641fe03735a4 ]] || fail "installed SETTINGS.CFG sha256"
grep -F -q '"Enabled"=dword:00000000' "${reg}"
grep -F -q '"Game"="gta:iv"' "${reg}"
if [[ -e ${fix}/steam-root/gtaiv-1080/GTAIV/commandline.txt ]]; then
  fail "settings step wrote commandline.txt"
fi
grep -F -q 'summary:' "${home}/first.txt"
log1=$(sed -n 's/^install-v1 log: //p' "${home}/first.txt")
[[ -n ${log1} && -f ${log1} ]] || fail "first run did not write a log"
grep -F -q 'summary:' "${log1}"
grep -F -q 'settings: installed tuned SETTINGS.CFG' "${log1}"
grep -F -q 'snow: set Enabled=dword:00000000' "${log1}"
vdf=${fix}/steam-root/userdata/1000/config/shortcuts.vdf
[[ -f ${vdf} ]] || fail "shortcuts.vdf was not created"
[[ -x ${home}/.local/share/gtac-retroid/gtac-native.sh ]] || fail "native wrapper was not installed"
grep -F -q 'Steam shortcut "GTA Connected (RP6 Launcher)" runs' "${home}/first.txt"
python3 - "${vdf}" "${home}/.local/share/gtac-retroid" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
dest = sys.argv[2]
armada = "/usr/libexec/armada/armada-game-launch %command%"
names = []
native = None
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
    if fields["AppName"] == "GTA Connected (RP6 Launcher)":
        native = fields
assert names.count("GTA Connected (RP6 Launcher)") == 1, names
assert names.count("GTA Connected") == 1, names
assert names.count("GTA Connected (Quick Join)") == 1, names
assert native is not None
assert vdf.normalize_exe(native["Exe"]) == dest + "/gtac-native.sh"
assert native["LaunchOptions"] == armada
PY
# The server file exists, and its contents stay out of the log.
if grep -F -q '203.0.113.10' "${log1}"; then
  fail "log printed the server file"
fi
sums=$(payload_sums "${home}" "${vdf}")
run_v1 "${home}" "${fix}" >"${home}/second.txt"
grep -F -q 'step controller: unchanged' "${home}/second.txt"
grep -F -q 'step connect: unchanged' "${home}/second.txt"
grep -F -q 'step shortcuts: unchanged' "${home}/second.txt"
grep -F -q 'step server: unchanged' "${home}/second.txt"
grep -F -q 'step settings: unchanged' "${home}/second.txt"
grep -F -q 'step snow: unchanged' "${home}/second.txt"
if grep -F -q '=changed' "${home}/second.txt"; then
  fail "second run reported a change"
fi
sums2=$(payload_sums "${home}" "${vdf}")
[[ ${sums} == "${sums2}" ]] || fail "second run changed an installed file"
python3 - "${vdf}" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
names = []
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
assert names.count("GTA Connected (RP6 Launcher)") == 1, names
PY

# A missing 1.0.8.0 stops before any install and prints the depot steps.
bare=$(mktemp -d)
bare_home=$(mktemp -d)
build_fixture "${bare}" no
set +e
run_v1 "${bare_home}" "${bare}" >"${bare_home}/missing.txt"
missing_rc=$?
set -e
[[ ${missing_rc} -ne 0 ]] || fail "missing exe exited 0"
grep -F -q 'download_depot 12210 12211' "${bare_home}/missing.txt"
grep -F -q 'step exe: skipped (1.0.8.0 not found)' "${bare_home}/missing.txt"
if [[ -e ${bare_home}/.local/share/gtac-retroid ]]; then
  fail "missing exe still installed scripts"
fi

# Steam running skips shortcuts and does not abort the other steps.
# /proc/<pid>/comm is the process name, so a copied coreutils binary named
# steam exits immediately. prctl sets that name on a sleeper instead.
python3 -c 'import ctypes, time; ctypes.CDLL("libc.so.6").prctl(15, b"steam", 0, 0, 0); time.sleep(120)' &
holder_pid=$!
sleep 0.2
comm=$(cat "/proc/${holder_pid}/comm" 2>/dev/null || true)
[[ ${comm} == steam ]] || fail "could not start a process named steam"
steam_home=$(mktemp -d)
set +e
run_v1 "${steam_home}" "${fix}" >"${steam_home}/steam.txt"
steam_rc=$?
set -e
kill "${holder_pid}" 2>/dev/null || true
wait "${holder_pid}" 2>/dev/null || true
[[ ${steam_rc} -eq 0 ]] || fail "steam-running install exited ${steam_rc}"
grep -F -q 'step shortcuts: skipped (Steam is running' "${steam_home}/steam.txt"
grep -F -q 'step controller: changed' "${steam_home}/steam.txt"
grep -F -q 'Steam shortcut "GTA Connected (RP6 Launcher)" was not written' "${steam_home}/steam.txt"
if [[ -e ${fix}/steam-root/userdata/1000/config/shortcuts.vdf ]]; then
  python3 - "${fix}/steam-root/userdata/1000/config/shortcuts.vdf" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
names = []
for _key, (_kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
# The earlier install already wrote one native entry. Steam running must not add another.
assert names.count("GTA Connected (RP6 Launcher)") == 1, names
PY
fi

# Wrong architecture stops before installing.
badarch=$(mktemp -d)
build_fixture "${badarch}" yes
printf 'x86_64\n' >"${badarch}/arch"
arch_home=$(mktemp -d)
set +e
run_v1 "${arch_home}" "${badarch}" >"${arch_home}/arch.txt"
arch_rc=$?
set -e
[[ ${arch_rc} -ne 0 ]] || fail "non-aarch64 preflight exited 0"
grep -F -q 'step preflight: skipped (arch is x86_64, need aarch64)' "${arch_home}/arch.txt"
if [[ -e ${arch_home}/.local/share/gtac-retroid ]]; then
  fail "failed preflight still installed scripts"
fi

echo install-v1-ok
