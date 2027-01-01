#!/usr/bin/env bash
# Fixture coverage for the settings and snow steps. No Steam client.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'settings-snow-ci: %s\n' "$1" >&2
  exit 1
}

build_fixture() {
  local fix=$1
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
launcher = fix / "steam-root/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/Launcher.exe"
launcher.write_bytes(mod.build_pe("PE32", (1, 10, 2, 0)))
(launcher.parent / "install.manifest").write_text("ModLauncherInstaller 1\n1.10.2\n", encoding="utf-8")
PY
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
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Mods\\\\Snow] 1700000000
"Enabled"=dword:00000000
EOF
}

write_cfg() {
  python3 - "$1" "$2" assets/gtaiv/SETTINGS.CFG <<'PY'
import pathlib
import sys
dest, mode, asset = sys.argv[1:]
data = bytearray(pathlib.Path(asset).read_bytes())
offs = (201, 592, 596, 600, 608)
if mode == "tuned":
    pass
elif mode == "untuned":
    for off in offs:
        data[off] = 0
    data[572] = 0x16
elif mode == "refresh":
    data[572] = 0x15
elif mode == "refresh-dirty":
    data[572] = 0x15
    data[201] = 0
elif mode == "short":
    data = bytearray(b"0123456789")
else:
    raise SystemExit(mode)
path = pathlib.Path(dest)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_bytes(data)
PY
}

write_reg() {
  local dest=$1
  local mode=$2
  local snow=""
  mkdir -p -- "$(dirname -- "${dest}")"
  case ${mode} in
    disabled) snow='[Software\\Jack'"'"'s Mini Network\\Grand Theft Auto Connected\\Mods\\Snow] 1700000000
"Enabled"=dword:00000000' ;;
    enabled) snow='[Software\\Jack'"'"'s Mini Network\\Grand Theft Auto Connected\\Mods\\Snow] 1700000000
"Enabled"=dword:00000001' ;;
    missing) snow="" ;;
    *) fail "unknown reg mode ${mode}" ;;
  esac
  cat >"${dest}" <<EOF
WINE REGISTRY Version 2
# sentinel-do-not-print
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected] 1700000000
"Game"="gta:iv"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Uninstall\\\\GTAC] 1700000000
"DisplayVersion"="1.10.2"
${snow}
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Mods\\\\DisableStoryMode] 1700000000
"Enabled"=dword:00000001
EOF
}

cfg_of() {
  printf '%s\n' "$1/pfx/drive_c/users/steamuser/AppData/Local/Rockstar Games/GTA IV/Settings/SETTINGS.CFG"
}

run_case() {
  local home=$1
  local pfx=$2
  shift 2
  HOME="${home}" \
    XDG_STATE_HOME="${home}/.local/state" \
    XDG_CONFIG_HOME="${home}/.config" \
    XDG_DATA_HOME="${home}/.local/share" \
    GTAC_PFX="${pfx}" \
    PATH="${fix}/bin:${PATH}" \
    bash scripts/install-v1.sh --fixture "${fix}" "$@"
}

backups() {
  find "$1/.local/state/gtac-retroid/backup" -type f -printf '%f\n' 2>/dev/null || true
}

assert_graphics() {
  python3 - "$1" "$2" assets/gtaiv/SETTINGS.CFG <<'PY'
import pathlib, sys
got = pathlib.Path(sys.argv[1]).read_bytes()
before = pathlib.Path(sys.argv[2]).read_bytes()
asset = pathlib.Path(sys.argv[3]).read_bytes()
offs = (201, 592, 596, 600, 608)
if len(got) != 1469:
    raise SystemExit("size %d" % len(got))
for off in offs:
    if got[off] != asset[off]:
        raise SystemExit("offset %d is %02x" % (off, got[off]))
if got[572] != before[572]:
    raise SystemExit("offset 572 changed from %02x to %02x" % (before[572], got[572]))
for i, (old, new) in enumerate(zip(before, got)):
    if i in offs:
        continue
    if old != new:
        raise SystemExit("untuned offset %d changed" % i)
PY
}

fix=$(mktemp -d)
build_fixture "${fix}"
asset_sha=25b36ab149dfb93f9b9516e9fc722ceaf47f2583577c66c8e92f641fe03735a4
[[ $(sha256sum -- assets/gtaiv/SETTINGS.CFG | awk '{print $1}') == "${asset_sha}" ]] || fail "asset sha256"

# Missing SETTINGS.CFG is installed from the asset. A disabled Snow key stays.
miss=$(mktemp -d)
miss_home=$(mktemp -d)
mkdir -p "${miss}/pfx"
write_reg "${miss}/pfx/user.reg" disabled
run_case "${miss_home}" "${miss}" >"${miss_home}/out.txt"
grep -F -q 'step settings: changed' "${miss_home}/out.txt"
grep -F -q 'step snow: unchanged' "${miss_home}/out.txt"
miss_cfg=$(cfg_of "${miss}")
[[ $(sha256sum -- "${miss_cfg}" | awk '{print $1}') == "${asset_sha}" ]] || fail "missing file was not the tuned asset"
if backups "${miss_home}" | grep -q .; then
  fail "installing a missing settings file created a backup"
fi
miss_log=$(sed -n 's/^install-v1 log: //p' "${miss_home}/out.txt")
grep -F -q 'settings: installed tuned SETTINGS.CFG' "${miss_log}"
grep -F -q 'snow: set Enabled' "${miss_log}" && fail "unchanged snow was logged as a write" || true
if grep -F -q 'sentinel-do-not-print' "${miss_log}"; then
  fail "log printed user.reg"
fi

# Existing untuned file: only the five graphics bytes change. Snow turns off.
# A second run changes nothing.
unt=$(mktemp -d)
unt_home=$(mktemp -d)
mkdir -p "${unt}/pfx"
unt_cfg=$(cfg_of "${unt}")
write_cfg "${unt_cfg}" untuned
cp -- "${unt_cfg}" "${unt_home}/before.cfg"
write_reg "${unt}/pfx/user.reg" enabled
cp -- "${unt}/pfx/user.reg" "${unt_home}/before.reg"
run_case "${unt_home}" "${unt}" >"${unt_home}/first.txt"
grep -F -q 'step settings: changed' "${unt_home}/first.txt"
grep -F -q 'step snow: changed' "${unt_home}/first.txt"
grep -F -q 'settings: set graphics bytes at offsets 201 592 596 600 608' "${unt_home}/first.txt"
assert_graphics "${unt_cfg}" "${unt_home}/before.cfg"
python3 - "${unt}/pfx/user.reg" "${unt_home}/before.reg" <<'PY'
import pathlib, sys
new = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines()
old = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").splitlines()
if "sentinel-do-not-print" not in "\n".join(new):
    raise SystemExit("sentinel lost")
if any("DisableStoryMode" in line for line in old) is False:
    raise SystemExit("fixture missing DisableStoryMode")
# The story-mode value stays enabled. Only the Snow value line changes.
story = [line for line in new if line.startswith('"Enabled"=')]
if story != ['"Enabled"=dword:00000000', '"Enabled"=dword:00000001']:
    raise SystemExit("enabled lines changed unexpectedly: %s" % story)
changed = [(a, b) for a, b in zip(old, new) if a != b]
if changed != [('"Enabled"=dword:00000001', '"Enabled"=dword:00000000')]:
    raise SystemExit("unexpected reg edits: %s" % changed)
if len(new) != len(old):
    raise SystemExit("reg line count changed")
PY
[[ $(backups "${unt_home}" | wc -l) -eq 2 ]] || fail "expected settings and user.reg backups"
run_case "${unt_home}" "${unt}" >"${unt_home}/second.txt"
grep -F -q 'step settings: unchanged' "${unt_home}/second.txt"
grep -F -q 'step snow: unchanged' "${unt_home}/second.txt"
if grep -F -q '=changed' "${unt_home}/second.txt"; then
  fail "second run reported a change"
fi
[[ $(backups "${unt_home}" | wc -l) -eq 2 ]] || fail "second run wrote a backup"
python3 - "${unt_cfg}" "${unt_home}/before.cfg" assets/gtaiv/SETTINGS.CFG <<'PY'
import pathlib, sys
got = pathlib.Path(sys.argv[1]).read_bytes()
before = pathlib.Path(sys.argv[2]).read_bytes()
asset = pathlib.Path(sys.argv[3]).read_bytes()
offs = {201, 592, 596, 600, 608}
expect = bytearray(before)
for off in offs:
    expect[off] = asset[off]
if bytes(expect) != got:
    raise SystemExit("second run bytes differ from the first edit")
PY

# Already tuned, snow already off.
done=$(mktemp -d)
done_home=$(mktemp -d)
mkdir -p "${done}/pfx"
done_cfg=$(cfg_of "${done}")
write_cfg "${done_cfg}" tuned
write_reg "${done}/pfx/user.reg" disabled
before_sum=$(sha256sum -- "${done_cfg}" "${done}/pfx/user.reg" | sha256sum)
run_case "${done_home}" "${done}" >"${done_home}/out.txt"
grep -F -q 'step settings: unchanged' "${done_home}/out.txt"
grep -F -q 'step snow: unchanged' "${done_home}/out.txt"
after_sum=$(sha256sum -- "${done_cfg}" "${done}/pfx/user.reg" | sha256sum)
[[ ${before_sum} == "${after_sum}" ]] || fail "already-tuned run changed a file"
if backups "${done_home}" | grep -q .; then
  fail "already-tuned run wrote a backup"
fi

# Offset 572 = 0x15 stays when the graphics bytes are already tuned.
cur=$(mktemp -d)
cur_home=$(mktemp -d)
mkdir -p "${cur}/pfx"
cur_cfg=$(cfg_of "${cur}")
write_cfg "${cur_cfg}" refresh
cp -- "${cur_cfg}" "${cur_home}/before.cfg"
write_reg "${cur}/pfx/user.reg" disabled
run_case "${cur_home}" "${cur}" >"${cur_home}/out.txt"
grep -F -q 'step settings: unchanged' "${cur_home}/out.txt"
cmp -s "${cur_cfg}" "${cur_home}/before.cfg" || fail "refresh-only file was rewritten"
python3 - "${cur_cfg}" <<'PY'
import pathlib, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
if data[572] != 0x15:
    raise SystemExit("offset 572 is %02x" % data[572])
PY

# Offset 572 = 0x15 stays while a wrong graphics byte is corrected.
dirty=$(mktemp -d)
dirty_home=$(mktemp -d)
mkdir -p "${dirty}/pfx"
dirty_cfg=$(cfg_of "${dirty}")
write_cfg "${dirty_cfg}" refresh-dirty
cp -- "${dirty_cfg}" "${dirty_home}/before.cfg"
write_reg "${dirty}/pfx/user.reg" disabled
run_case "${dirty_home}" "${dirty}" >"${dirty_home}/out.txt"
grep -F -q 'step settings: changed' "${dirty_home}/out.txt"
grep -F -q 'step snow: unchanged' "${dirty_home}/out.txt"
assert_graphics "${dirty_cfg}" "${dirty_home}/before.cfg"
python3 - "${dirty_cfg}" <<'PY'
import pathlib, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
if data[572] != 0x15:
    raise SystemExit("offset 572 is %02x" % data[572])
if data[201] != 0x01:
    raise SystemExit("offset 201 is %02x" % data[201])
PY

# Wrong size is skipped and left alone.
short=$(mktemp -d)
short_home=$(mktemp -d)
mkdir -p "${short}/pfx"
short_cfg=$(cfg_of "${short}")
write_cfg "${short_cfg}" short
cp -- "${short_cfg}" "${short_home}/before.cfg"
write_reg "${short}/pfx/user.reg" disabled
run_case "${short_home}" "${short}" >"${short_home}/out.txt"
grep -F -q 'step settings: skipped (SETTINGS.CFG is 10 bytes, expected 1469)' "${short_home}/out.txt"
cmp -s "${short_cfg}" "${short_home}/before.cfg" || fail "wrong-size file was rewritten"

# Missing Snow key is added. Neighbor keys stay.
add=$(mktemp -d)
add_home=$(mktemp -d)
mkdir -p "${add}/pfx"
add_cfg=$(cfg_of "${add}")
write_cfg "${add_cfg}" tuned
write_reg "${add}/pfx/user.reg" missing
cp -- "${add}/pfx/user.reg" "${add_home}/before.reg"
run_case "${add_home}" "${add}" >"${add_home}/out.txt"
grep -F -q 'step snow: changed' "${add_home}/out.txt"
grep -F -q 'step settings: unchanged' "${add_home}/out.txt"
python3 - "${add}/pfx/user.reg" "${add_home}/before.reg" <<'PY'
import pathlib, sys
new = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines()
old = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").splitlines()
if new[:len(old)] != old:
    raise SystemExit("existing registry lines changed")
extra = new[len(old):]
if len(extra) != 2:
    raise SystemExit("expected one new section, got %s" % extra)
if not extra[0].startswith("[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Mods\\\\Snow] "):
    raise SystemExit("bad header %s" % extra[0])
if extra[1] != '"Enabled"=dword:00000000':
    raise SystemExit("bad value %s" % extra[1])
if '"Enabled"=dword:00000001' not in new:
    raise SystemExit("story mode value lost")
PY

# Dry-run writes nothing.
dry=$(mktemp -d)
dry_home=$(mktemp -d)
mkdir -p "${dry}/pfx"
dry_cfg=$(cfg_of "${dry}")
write_cfg "${dry_cfg}" untuned
write_reg "${dry}/pfx/user.reg" enabled
before_sum=$(sha256sum -- "${dry_cfg}" "${dry}/pfx/user.reg" | sha256sum)
run_case "${dry_home}" "${dry}" --dry-run >"${dry_home}/out.txt"
grep -F -q 'dry-run: would set the tuned graphics bytes' "${dry_home}/out.txt"
grep -F -q 'dry-run: would set Snow Enabled to 0' "${dry_home}/out.txt"
grep -F -q 'dry-run: log file was not written' "${dry_home}/out.txt"
after_sum=$(sha256sum -- "${dry_cfg}" "${dry}/pfx/user.reg" | sha256sum)
[[ ${before_sum} == "${after_sum}" ]] || fail "dry-run changed a file"
if backups "${dry_home}" | grep -q .; then
  fail "dry-run wrote a backup"
fi
if find "${dry_home}/.local/state" -name 'install-v1-*.log' 2>/dev/null | grep -q .; then
  fail "dry-run wrote the v1 log"
fi

# A running game skips both steps.
play=$(mktemp -d)
play_home=$(mktemp -d)
mkdir -p "${play}/pfx"
play_cfg=$(cfg_of "${play}")
write_cfg "${play_cfg}" untuned
write_reg "${play}/pfx/user.reg" enabled
before_sum=$(sha256sum -- "${play_cfg}" "${play}/pfx/user.reg" | sha256sum)
python3 -c 'import ctypes, time; ctypes.CDLL("libc.so.6").prctl(15, b"GTAIV.exe", 0, 0, 0); time.sleep(120)' &
play_pid=$!
cleanup() { kill "${play_pid}" 2>/dev/null || true; wait "${play_pid}" 2>/dev/null || true; }
trap cleanup EXIT
sleep 0.2
[[ $(cat "/proc/${play_pid}/comm") == GTAIV.exe ]] || fail "could not start a process named GTAIV.exe"
run_case "${play_home}" "${play}" >"${play_home}/out.txt"
grep -F -q 'step settings: skipped (game or wineserver is running)' "${play_home}/out.txt"
grep -F -q 'step snow: skipped (game or wineserver is running)' "${play_home}/out.txt"
after_sum=$(sha256sum -- "${play_cfg}" "${play}/pfx/user.reg" | sha256sum)
[[ ${before_sum} == "${after_sum}" ]] || fail "running game still changed a file"
if backups "${play_home}" | grep -q .; then
  fail "running game still wrote a backup"
fi
cleanup
trap - EXIT

if [[ -e ${fix}/steam-root/gtaiv-1080/GTAIV/commandline.txt ]]; then
  fail "a settings run wrote commandline.txt"
fi

echo settings-snow-ok
