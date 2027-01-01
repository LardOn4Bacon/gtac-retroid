#!/usr/bin/env bash
# Dry-run and host checks for scripts/install-gtac-client.sh. No download, no Proton launch.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'install-gtac-ci: %s\n' "$1" >&2
  exit 1
}

require_line() {
  local file=$1
  local text=$2
  if ! grep -F -q -e "${text}" "${file}"; then
    printf 'install-gtac-ci: missing text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

refuse_line() {
  local file=$1
  local text=$2
  if grep -F -q -e "${text}" "${file}"; then
    printf 'install-gtac-ci: unexpected text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

expect_rc() {
  local want=$1
  shift
  set +e
  "$@" >/tmp/install-rc.txt 2>&1
  local rc=$?
  set -e
  if [[ ${rc} -ne ${want} ]]; then
    printf 'install-gtac-ci: %s exited %s, want %s\n' "$1" "${rc}" "${want}" >&2
    cat /tmp/install-rc.txt >&2
    exit 1
  fi
}

python3 - <<'PY'
import pathlib
import re
from urllib.parse import urlsplit

text = pathlib.Path("scripts/install-gtac-client.sh").read_text()
urls = re.findall(r"https?://[^\s)'\"]+", text)
allowed = {"gtaconnected.com", "wiki.gtaconnected.com", "blog.lightwo.net"}
if not urls:
    raise SystemExit("install script has no URLs")
for url in urls:
    host = urlsplit(url).hostname
    if host not in allowed:
        raise SystemExit("unexpected URL host %s in %s" % (host, url))
pinned = "https://gtaconnected.com/downloads/client/GTAC-Setup.zip"
if pinned not in urls:
    raise SystemExit("pinned client URL is missing")
if "42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d" not in text:
    raise SystemExit("pinned zip sha256 is missing")
if "35580b48986e128c364bd2ec9889d58758f09e9a445fbf02e65a82e5735c629a" not in text:
    raise SystemExit("pinned exe sha256 is missing")
PY

expect_rc 0 bash scripts/install-gtac-client.sh --check-url 'https://gtaconnected.com/downloads/client/GTAC-Setup.zip'
require_line /tmp/install-rc.txt "accepted:"

expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://example.com/GTAC-Setup.zip'
require_line /tmp/install-rc.txt "refused:"

expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'http://gtaconnected.com/downloads/client/GTAC-Setup.zip'
expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://www.gtaconnected.com/downloads/client/GTAC-Setup.zip'
expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://user:pass@gtaconnected.com/downloads/client/GTAC-Setup.zip'
expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://gtaconnected.com:8443/downloads/client/GTAC-Setup.zip'
expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://gtaconnected.com.evil.example/GTAC-Setup.zip'
expect_rc 1 bash scripts/install-gtac-client.sh --check-url 'https://notgtaconnected.com/GTAC-Setup.zip'

work=$(mktemp -d)
printf 'hello' >"${work}/plain.bin"
python3 - "${work}" <<'PY'
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
(root / "mod.bin").write_bytes("/silent".encode("utf-16le"))
(root / "inno.bin").write_bytes(b"Inno Setup Setup Data")
(root / "nsis.bin").write_bytes(b"NullsoftInst")
(root / "both.bin").write_bytes(b"Inno Setup" + "/silent".encode("utf-16le"))
PY

bash scripts/install-gtac-client.sh --classify "${work}/mod.bin" >/tmp/install-class.txt
require_line /tmp/install-class.txt "modlauncher"
bash scripts/install-gtac-client.sh --classify "${work}/inno.bin" >/tmp/install-class.txt
require_line /tmp/install-class.txt "inno"
bash scripts/install-gtac-client.sh --classify "${work}/nsis.bin" >/tmp/install-class.txt
require_line /tmp/install-class.txt "nsis"
bash scripts/install-gtac-client.sh --classify "${work}/plain.bin" >/tmp/install-class.txt
require_line /tmp/install-class.txt "unknown"
bash scripts/install-gtac-client.sh --classify "${work}/both.bin" >/tmp/install-class.txt
require_line /tmp/install-class.txt "unknown"

mkdir -p "${work}/home" "${work}/bin" "${work}/steam-root/config" \
  "${work}/media/SR256/gtac/prefix" \
  "${work}/media/SR256/steamapps/compatdata/12210" \
  "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)" \
  "${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64"
printf 'SECRET_CONFIG_VDF_MARKER\n' >"${work}/steam-root/config/config.vdf"
cat >"${work}/bin/curl" <<'EOF'
#!/bin/sh
echo curl-invoked >>"${CURL_LOG:?}"
exit 99
EOF
chmod +x "${work}/bin/curl"
cat >"${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/proton" <<'EOF'
#!/bin/sh
echo launched >"$(dirname "$0")/launched"
exit 99
EOF
chmod +x "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/proton"
cat >"${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/proton %verb%"
	"require_tool_appid"		"1628350"
}
EOF
cat >"${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point" <<'EOF'
#!/bin/sh
echo entry >"$(dirname "$0")/launched"
exit 99
EOF
chmod +x "${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point"
cat >"${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/_v2-entry-point --verb=%verb% --"
}
EOF
cat >"${work}/media/SR256/steamapps/appmanifest_1628350.acf" <<'EOF'
"AppState"
{
	"appid"		"1628350"
	"installdir"		"SteamLinuxRuntime_4-arm64"
}
EOF
cat >"${work}/libraryfolders.vdf" <<'EOF'
"libraryfolders"
{
	"0"
	{
		"path"		"@FIXTURE@/steam-root"
		"apps"		{}
	}
	"1"
	{
		"path"		"@FIXTURE@/media/SR256"
		"apps"		{ "12210" "1" }
	}
}
EOF
python3 - "${work}" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path(sys.argv[1])
game = root / "media/SR256/gtaiv-1080/GTAIV"
game.mkdir(parents=True)
(game / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
PY

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"
export PATH="${work}/bin:${PATH}"
export CURL_LOG="${work}/curl-invoked"
unset DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR || true

bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" >/tmp/install-dry.txt
require_line /tmp/install-dry.txt "pinned url: https://gtaconnected.com/downloads/client/GTAC-Setup.zip"
require_line /tmp/install-dry.txt "42559acc238f439ada6db52a3b84c317ca1803160cca73b7fba604fdc077719d"
require_line /tmp/install-dry.txt "35580b48986e128c364bd2ec9889d58758f09e9a445fbf02e65a82e5735c629a"
require_line /tmp/install-dry.txt "installer type: modlauncher"
require_line /tmp/install-dry.txt "silent args: /silent"
require_line /tmp/install-dry.txt "Game EXE Path is a registry value"
require_line /tmp/install-dry.txt "user.reg DisplayVersion: none"
require_line /tmp/install-dry.txt "verb: run"
grep '^command:' /tmp/install-dry.txt >/tmp/install-dry-cmd.txt
require_line /tmp/install-dry-cmd.txt "reg"
require_line /tmp/install-dry-cmd.txt "REG_SZ"
refuse_line /tmp/install-dry-cmd.txt "%verb%"
require_line /tmp/install-dry.txt "game exe candidate:"
require_line /tmp/install-dry.txt "file version: 1.0.8.0"
require_line /tmp/install-dry.txt "payload url: not present as text in the pinned stub"
require_line /tmp/install-dry.txt "install.manifest: none"
require_line /tmp/install-dry.txt "prefix version: none"
require_line /tmp/install-dry.txt "dry-run: proton was not started"
require_line /tmp/install-dry.txt "dry-run: log file was not written"
require_line /tmp/install-dry.txt "selection note: choice, not the tool Steam selects for app 12210"
grep '^command:' /tmp/install-dry.txt >/tmp/install-cmd.txt
require_line /tmp/install-cmd.txt "GTAC-Setup.exe"
require_line /tmp/install-cmd.txt "/silent"
require_line /tmp/install-cmd.txt "_v2-entry-point"
require_line /tmp/install-cmd.txt "--verb=waitforexitandrun"
require_line /tmp/install-cmd.txt "waitforexitandrun"
refuse_line /tmp/install-cmd.txt "%verb%"
require_line /tmp/install-dry.txt "prefix: ${work}/media/SR256/gtac/prefix"
require_line /tmp/install-cmd.txt "gtac/prefix"
require_line /tmp/install-cmd.txt "STEAM_COMPAT_DATA_PATH="
refuse_line /tmp/install-dry.txt "compatdata/12210"
refuse_line /tmp/install-cmd.txt "compatdata/12210"
require_line /tmp/install-cmd.txt "STEAM_COMPAT_CLIENT_INSTALL_PATH="
refuse_line /tmp/install-cmd.txt "PROTON_NO_FSYNC"
refuse_line /tmp/install-cmd.txt "PROTON_NO_ESYNC"
refuse_line /tmp/install-cmd.txt "availablevidmem"
refuse_line /tmp/install-dry.txt "SECRET_CONFIG_VDF_MARKER"
if [[ -e ${CURL_LOG} ]]; then
  fail "dry-run invoked curl"
fi
if [[ -d ${XDG_STATE_HOME}/gtac-retroid/cache ]]; then
  fail "dry-run created the download cache"
fi
if [[ -e "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/launched" ]]; then
  fail "dry-run executed Proton"
fi

bash scripts/install-gtac-client.sh --dry-run --gui --fixture "${work}" >/tmp/install-gui.txt
grep '^command:' /tmp/install-gui.txt >/tmp/install-gui-cmd.txt
refuse_line /tmp/install-gui-cmd.txt "/silent"
refuse_line /tmp/install-gui-cmd.txt "%verb%"
require_line /tmp/install-gui.txt "gui: not passing a silent switch"
require_line /tmp/install-gui-cmd.txt "waitforexitandrun"
require_line /tmp/install-gui-cmd.txt "GTAC-Setup.exe"

python3 - "${work}" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
programs = Path(sys.argv[1]) / "media/SR256/gtac/prefix/pfx/drive_c/Program Files/GTA Connected"
programs.mkdir(parents=True)
(programs / "Launcher.exe").write_bytes(mod.build_pe("PE32", (1, 10, 2, 0)))
PY
bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" >/tmp/install-programs.txt
require_line /tmp/install-programs.txt "install.manifest: none"
refuse_line /tmp/install-programs.txt "already installed"

python3 - "${work}" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
install = Path(sys.argv[1]) / "media/SR256/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
install.mkdir(parents=True)
(install / "Launcher.exe").write_bytes(mod.build_pe("PE32", (1, 10, 2, 0)))
(install / "install.manifest").write_text("ModLauncherInstaller 1\n1.10.2\n", encoding="utf-8")
PY

unset DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR || true
bash scripts/install-gtac-client.sh --dry-run --launch --fixture "${work}" >/tmp/install-launch.txt
require_line /tmp/install-launch.txt "already installed"
require_line /tmp/install-launch.txt "nothing to install"
require_line /tmp/install-launch.txt "install.manifest line 1: ModLauncherInstaller 1"
require_line /tmp/install-launch.txt "installed version: 1.10.2"
require_line /tmp/install-launch.txt "file version: 1.10.2.0"
require_line /tmp/install-launch.txt "launch cwd: ${work}/media/SR256/gtac/prefix/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
grep '^command:' /tmp/install-launch.txt >/tmp/install-launch-cmd.txt
require_line /tmp/install-launch-cmd.txt "Launcher.exe"
require_line /tmp/install-launch-cmd.txt "( cd "
require_line /tmp/install-launch-cmd.txt "waitforexitandrun"
refuse_line /tmp/install-launch-cmd.txt "%verb%"
require_line /tmp/install-launch-cmd.txt "WAYLAND_DISPLAY=wayland-1"
require_line /tmp/install-launch-cmd.txt "DISPLAY=:0"
require_line /tmp/install-launch-cmd.txt "XDG_RUNTIME_DIR=/run/user/$(id -u)"
refuse_line /tmp/install-launch-cmd.txt "GTAC-Setup.exe"
refuse_line /tmp/install-launch-cmd.txt "availablevidmem"
refuse_line /tmp/install-launch-cmd.txt "PROTON_NO_FSYNC"
if [[ -e ${CURL_LOG} ]]; then
  fail "launch dry-run invoked curl"
fi

bash scripts/install-gtac-client.sh --dry-run --launch --no-fsync --no-esync --availablevidmem --fixture "${work}" >/tmp/install-opt.txt
grep '^command:' /tmp/install-opt.txt >/tmp/install-opt-cmd.txt
refuse_line /tmp/install-opt-cmd.txt "%verb%"
require_line /tmp/install-opt-cmd.txt "PROTON_NO_FSYNC=1"
require_line /tmp/install-opt-cmd.txt "PROTON_NO_ESYNC=1"
require_line /tmp/install-opt-cmd.txt "availablevidmem"
require_line /tmp/install-opt-cmd.txt "2452.0"

zpath=$(sed -n 's/^game exe windows path: //p' /tmp/install-dry.txt | head -n 1)
[[ -n ${zpath} ]] || fail "dry-run did not print a Z: game path"
[[ ${zpath} == Z:* ]] || fail "game path does not use the Z: drive"
escaped=${zpath//\\/\\\\}
mkdir -p "${work}/media/SR256/gtac/prefix/pfx"
cat >"${work}/media/SR256/gtac/prefix/pfx/user.reg" <<EOF
WINE REGISTRY Version 2
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected] 1700000000
"Installation Directory"="C:\\\\users\\\\steamuser\\\\AppData\\\\Local\\\\Jack's Mini Network\\\\Grand Theft Auto Connected"
"Game"="gta:iv"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Uninstall\\\\GTAC] 1700000000
"DisplayVersion"="1.10.2"
[Software\\\\Jack's Mini Network\\\\Grand Theft Auto Connected\\\\Grand Theft Auto IV] 1700000000
"Game EXE Path"="${escaped}"
EOF
bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" >/tmp/install-reg.txt
require_line /tmp/install-reg.txt "installed version source: user.reg DisplayVersion"
require_line /tmp/install-reg.txt "installed version: 1.10.2"
require_line /tmp/install-reg.txt "game exe path already set"
require_line /tmp/install-reg.txt "already installed"
if grep -q '^command:' /tmp/install-reg.txt; then
  fail "registry already matched and the dry-run still printed a command"
fi

bash scripts/install-gtac-client.sh --fixture "${work}" >/tmp/install-skip.txt
require_line /tmp/install-skip.txt "already installed"
require_line /tmp/install-skip.txt "nothing to install"
skip_log=$(sed -n 's/^log file: //p' /tmp/install-skip.txt)
[[ -n ${skip_log} && -f ${skip_log} ]] || fail "idempotent run did not write a log"
if [[ -e ${CURL_LOG} ]]; then
  fail "idempotent run invoked curl"
fi
if [[ -e "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/launched" ]]; then
  fail "idempotent run executed Proton"
fi

printf 'GE-Proton11-11\n' >"${work}/media/SR256/gtac/prefix/version"
bash scripts/install-gtac-client.sh --dry-run --launch --fixture "${work}" >/tmp/install-mismatch.txt
require_line /tmp/install-mismatch.txt "prefix version: GE-Proton11-11"
require_line /tmp/install-mismatch.txt "warning: prefix version GE-Proton11-11 does not match Proton 11.0 (ARM64)"
require_line /tmp/install-mismatch.txt "Upgrading prefix from GE-Proton11-11 to 11.0-100"
require_line /tmp/install-mismatch.txt "Prefix has an invalid version?!"
require_line /tmp/install-mismatch.txt "rundll32.exe: c0000135"

ge="${work}/steam-root/compatibilitytools.d/Proton-GE Latest-aarch64"
mkdir -p "${ge}"
printf '#!/bin/sh\nexit 99\n' >"${ge}/proton"
chmod +x "${ge}/proton"
printf '1792433767 GE-Proton11-11\n' >"${ge}/version"
cat >"${ge}/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/proton %verb%"
}
EOF
bash scripts/install-gtac-client.sh --dry-run --launch --fixture "${work}" >/tmp/install-ge.txt
require_line /tmp/install-ge.txt "proton from prefix version: ${ge}"
require_line /tmp/install-ge.txt "selection note: prefix version or config_info names this Proton."
refuse_line /tmp/install-ge.txt "warning: prefix version GE-Proton11-11 does not match"
grep '^command:' /tmp/install-ge.txt >/tmp/install-ge-cmd.txt
refuse_line /tmp/install-ge-cmd.txt "%verb%"
require_line /tmp/install-ge-cmd.txt "waitforexitandrun"

python3 - "${work}" <<'PY'
import importlib.util
import sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
bad = Path(sys.argv[1]) / "bad-game/GTAIV"
bad.mkdir(parents=True)
(bad / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 2, 0, 59)))
PY
GTAIV_108_DIR="${work}/bad-game" bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" >/tmp/install-ce.txt
require_line /tmp/install-ce.txt "game exe candidate rejected (file version is not 1.0.8.0)"
require_line /tmp/install-ce.txt "game exe path: not set (no verified 1.0.8.0 exe)"
if grep -q 'reg add' /tmp/install-ce.txt || grep -q 'REG_SZ' /tmp/install-ce.txt; then
  fail "a non-1.0.8.0 exe was given a Game EXE Path"
fi

printf '%s\n' "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)" >"${work}/media/SR256/gtac/prefix/config_info"
bash scripts/install-gtac-client.sh --dry-run --launch --fixture "${work}" >/tmp/install-config-info.txt
require_line /tmp/install-config-info.txt "proton from prefix config_info: ${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)"
require_line /tmp/install-config-info.txt "warning: prefix version GE-Proton11-11 does not match Proton 11.0 (ARM64)"

# --prefix still wins, and an empty Steam compatdata folder is not the default.
bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" \
  --prefix "${work}/custom-prefix" >/tmp/install-prefix-override.txt
require_line /tmp/install-prefix-override.txt "prefix: ${work}/custom-prefix"
refuse_line /tmp/install-prefix-override.txt "compatdata/12210"

python3 - "${work}/media/SR256/gtac/prefix/pfx/user.reg" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
if '"Game"="gta:iv"' not in text:
    raise SystemExit("fixture Game value missing")
path.write_text(text.replace('"Game"="gta:iv"', '"Game"="gta:iii"'), encoding="utf-8")
PY
before_game=$(sha256sum -- "${work}/media/SR256/gtac/prefix/pfx/user.reg" | awk '{print $1}')
bash scripts/install-gtac-client.sh --dry-run --fixture "${work}" >/tmp/install-game-dry.txt
require_line /tmp/install-game-dry.txt "game differs from gta:iv: gta:iii"
require_line /tmp/install-game-dry.txt "dry-run: would set Game=gta:iv"
after_game=$(sha256sum -- "${work}/media/SR256/gtac/prefix/pfx/user.reg" | awk '{print $1}')
[[ ${before_game} == "${after_game}" ]] || fail "dry-run wrote the Game registry value"
bash scripts/install-gtac-client.sh --fixture "${work}" >/tmp/install-game.txt
require_line /tmp/install-game.txt "game: set Game=gta:iv"
grep -F -q '"Game"="gta:iv"' "${work}/media/SR256/gtac/prefix/pfx/user.reg" || fail "Game was not set to gta:iv"
bash scripts/install-gtac-client.sh --fixture "${work}" >/tmp/install-game-again.txt
require_line /tmp/install-game-again.txt "game already set: gta:iv"
grep -F -q '"Game"="gta:iv"' "${work}/media/SR256/gtac/prefix/pfx/user.reg" || fail "second run lost Game=gta:iv"
echo install-gtac-ok
