#!/usr/bin/env bash
# Command-line checks for scripts/proton-smoke.sh. No Proton install is launched.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'proton-smoke-ci: %s\n' "$1" >&2
  exit 1
}

require_line() {
  local file=$1
  local text=$2
  if ! grep -F -q -e "${text}" "${file}"; then
    printf 'proton-smoke-ci: missing text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

refuse_line() {
  local file=$1
  local text=$2
  if grep -F -q -e "${text}" "${file}"; then
    printf 'proton-smoke-ci: unexpected text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

echo '64cc040b219626dd122fbbbc965e72fec37970cad7d47e75e89020dc189c4f7f  src/smoke/smoke-i686.exe' | sha256sum -c -
python3 scripts/exe_version.py --file src/smoke/smoke-i686.exe >/tmp/smoke-pe.txt
require_line /tmp/smoke-pe.txt "machine: PE32"
if ! grep -q 'machine: I386' src/smoke/smoke.c; then
  fail "smoke source does not print machine I386"
fi
if ! grep -q 'return 42' src/smoke/smoke.c; then
  fail "smoke source does not exit 42"
fi

write_proton() {
  local dir=$1
  mkdir -p -- "${dir}"
  cat >"${dir}/proton"
  chmod +x "${dir}/proton"
}

work=$(mktemp -d)
mkdir -p "${work}/home" "${work}/steam-root/config"
printf 'SECRET_CONFIG_VDF_MARKER\n' >"${work}/steam-root/config/config.vdf"

write_proton "${work}/steam-root/compatibilitytools.d/Proton-CachyOS Latest-arm64" <<'EOF'
#!/bin/sh
echo fex > "$(dirname "$0")/launched"
exit 99
EOF
cat >"${work}/steam-root/compatibilitytools.d/Proton-CachyOS Latest-arm64/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/proton run"
}
EOF

write_proton "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)" <<'EOF'
#!/bin/sh
echo launched > "$(dirname "$0")/launched"
exit 99
EOF
cat >"${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/proton %verb%"
	"require_tool_appid"		"1628350"
}
EOF
mkdir -p "${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64"
cat >"${work}/media/SR256/steamapps/common/SteamLinuxRuntime_4-arm64/_v2-entry-point" <<'EOF'
#!/bin/sh
echo entry > "$(dirname "$0")/launched"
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

write_proton "${work}/media/SR256/steamapps/common/Proton Experimental (ARM64)" <<'EOF'
#!/bin/sh
echo launched > "$(dirname "$0")/launched"
exit 99
EOF
cat >"${work}/media/SR256/steamapps/common/Proton Experimental (ARM64)/toolmanifest.vdf" <<'EOF'
"manifest"
{
	"commandline"		"/proton run"
}
EOF

cat >"${work}/libraryfolders.vdf" <<'EOF'
"libraryfolders"
{
	"0"
	{
		"path"		"@FIXTURE@/steam-root"
		"apps"		{ "228980" "1" }
	}
	"1"
	{
		"path"		"@FIXTURE@/media/SR256"
		"apps"		{ "12210" "1" }
	}
}
EOF

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"

bash scripts/proton-smoke.sh --dry-run --fixture "${work}" >/tmp/proton-dry.txt
require_line /tmp/proton-dry.txt "proton choice:"
require_line /tmp/proton-dry.txt "Proton 11.0 (ARM64)"
require_line /tmp/proton-dry.txt "selection note: choice, not the tool Steam selects for app 12210"
require_line /tmp/proton-dry.txt "inspect: require_tool_appid: 1628350"
require_line /tmp/proton-dry.txt "SteamLinuxRuntime_4-arm64"
require_line /tmp/proton-dry.txt "inspect: runtime name contains arm64: yes"
require_line /tmp/proton-dry.txt "inspect: toolmanifest commandline: /proton %verb%"
require_line /tmp/proton-dry.txt "inspect: runtime commandline: /_v2-entry-point --verb=%verb% --"
require_line /tmp/proton-dry.txt "verb: waitforexitandrun"
grep '^command:' /tmp/proton-dry.txt >/tmp/proton-cmd.txt
refuse_line /tmp/proton-cmd.txt "%verb%"
require_line /tmp/proton-cmd.txt "--verb=waitforexitandrun"
require_line /tmp/proton-cmd.txt "waitforexitandrun"
require_line /tmp/proton-dry.txt "launch: steam linux runtime entry point, then the proton commandline from toolmanifest.vdf"
require_line /tmp/proton-dry.txt "inspect: proton script mentions fex: no"
require_line /tmp/proton-dry.txt "STEAM_COMPAT_DATA_PATH="
require_line /tmp/proton-dry.txt "STEAM_COMPAT_CLIENT_INSTALL_PATH="
require_line /tmp/proton-dry.txt "smoke-prefix"
require_line /tmp/proton-dry.txt "_v2-entry-point"
require_line /tmp/proton-dry.txt "waitforexitandrun"
require_line /tmp/proton-dry.txt "smoke-i686.exe"
require_line /tmp/proton-dry.txt "--marker="
require_line /tmp/proton-dry.txt "dry-run: proton was not started"
require_line /tmp/proton-dry.txt "dry-run: log file was not written"
refuse_line /tmp/proton-dry.txt "SECRET_CONFIG_VDF_MARKER"
refuse_line /tmp/proton-dry.txt "compatdata/12210"
refuse_line /tmp/proton-dry.txt "PROTON_NO_FSYNC"
refuse_line /tmp/proton-dry.txt "PROTON_NO_ESYNC"
refuse_line /tmp/proton-dry.txt "availablevidmem"
if [[ -d ${XDG_STATE_HOME}/gtac-retroid/smoke-prefix ]]; then
  fail "dry-run created the smoke prefix"
fi
if [[ -e ${work}/media/SR256/steamapps/common/Proton\ 11.0\ \(ARM64\)/launched ]]; then
  fail "dry-run executed Proton"
fi
if compgen -G "${XDG_STATE_HOME}/gtac-retroid/proton-smoke-*.log" >/dev/null; then
  fail "dry-run wrote a log"
fi

# Explicit --proton beats the documented order.
bash scripts/proton-smoke.sh --dry-run --fixture "${work}" \
  --proton "${work}/media/SR256/steamapps/common/Proton Experimental (ARM64)" \
  >/tmp/proton-explicit.txt
require_line /tmp/proton-explicit.txt "proton choice: ${work}/media/SR256/steamapps/common/Proton Experimental (ARM64)"
require_line /tmp/proton-explicit.txt "selection note: explicit --proton"
require_line /tmp/proton-explicit.txt "launch: proton commandline from toolmanifest.vdf, no required runtime"
refuse_line /tmp/proton-explicit.txt "_v2-entry-point"

# Without Proton 11, CachyOS is next, and its script is recorded as mentioning fex.
rm -rf "${work}/media/SR256/steamapps/common/Proton 11.0 (ARM64)"
bash scripts/proton-smoke.sh --dry-run --fixture "${work}" >/tmp/proton-cachy.txt
require_line /tmp/proton-cachy.txt "Proton-CachyOS Latest-arm64"
require_line /tmp/proton-cachy.txt "inspect: proton script mentions fex: yes"
require_line /tmp/proton-cachy.txt "launch: proton commandline from toolmanifest.vdf, no required runtime"
refuse_line /tmp/proton-cachy.txt "_v2-entry-point"

# The game prefix is not the smoke prefix.
mkdir -p "${work}/media/SR256/steamapps/compatdata/12210" "${work}/media/SR256/gtac/prefix"
set +e
bash scripts/proton-smoke.sh --dry-run --fixture "${work}" \
  --prefix "${work}/media/SR256/steamapps/compatdata/12210" >/tmp/proton-refuse.txt 2>&1
refuse_rc=$?
set -e
[[ ${refuse_rc} -ne 0 ]] || fail "12210 prefix was accepted"
require_line /tmp/proton-refuse.txt "refusing the app 12210 prefix"
set +e
bash scripts/proton-smoke.sh --dry-run --fixture "${work}" \
  --prefix "${work}/media/SR256/gtac/prefix" >/tmp/proton-refuse-gtac.txt 2>&1
refuse_gtac_rc=$?
set -e
[[ ${refuse_gtac_rc} -ne 0 ]] || fail "GTAC client prefix was accepted"
require_line /tmp/proton-refuse-gtac.txt "refusing the GTAC client prefix"

# A good marker skips the launch.
marker=${XDG_STATE_HOME}/gtac-retroid/smoke-marker
mkdir -p "$(dirname "${marker}")"
printf 'machine: I386\nexit: 42\n' >"${marker}"
bash scripts/proton-smoke.sh --fixture "${work}" >/tmp/proton-skip.txt
require_line /tmp/proton-skip.txt "already smoked; marker present"
require_line /tmp/proton-skip.txt "nothing to launch"
if [[ -e ${work}/steam-root/compatibilitytools.d/Proton-CachyOS\ Latest-arm64/launched ]]; then
  fail "idempotent run executed Proton"
fi
skip_log=$(sed -n 's/^log file: //p' /tmp/proton-skip.txt)
[[ -n ${skip_log} && -f ${skip_log} ]] || fail "idempotent run did not write a log"

# --force --dry-run still prints a command when the marker is good.
bash scripts/proton-smoke.sh --force --dry-run --fixture "${work}" >/tmp/proton-force.txt
require_line /tmp/proton-force.txt "command:"
refuse_line /tmp/proton-force.txt "nothing to launch"
grep '^command:' /tmp/proton-force.txt >/tmp/proton-force-cmd.txt
refuse_line /tmp/proton-force-cmd.txt "%verb%"
