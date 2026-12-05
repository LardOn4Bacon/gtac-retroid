#!/usr/bin/env bash
# CI checks for scripts/probe.sh. Fixture mode must not read the live system.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'probe-ci: %s\n' "$1" >&2
  exit 1
}

require_line() {
  local file=$1
  local text=$2
  if ! grep -F -q -e "${text}" "${file}"; then
    printf 'probe-ci: missing text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

section_body() {
  local file=$1
  local header=$2
  awk -v h="${header}" '
    $0 == h { p = 1; next }
    /^===== / { if (p) exit }
    p { print }
  ' "${file}"
}

require_in_section() {
  local file=$1
  local header=$2
  local text=$3
  local body
  body=$(section_body "${file}" "${header}")
  if ! printf '%s\n' "${body}" | grep -F -q -e "${text}"; then
    printf 'probe-ci: section %s missing %s\n' "${header}" "${text}" >&2
    printf '%s\n' "${body}" >&2
    exit 1
  fi
}

if grep -nE '/var/home/armada|getent[[:space:]]+passwd[[:space:]]+armada' scripts/probe.sh; then
  fail "script hardcodes the armada account or home"
fi

if grep -nE '^[[:space:]]*(cat|source|\.)[[:space:]].*(config\.vdf|loginusers\.vdf|registry\.vdf)' scripts/probe.sh; then
  fail "script reads a Steam login or config file"
fi

help_before=$(find "${HOME}" -maxdepth 1 -name 'gtac-retroid-probe-*.log' | wc -l)
bash scripts/probe.sh --help >/tmp/probe-help.txt
help_after=$(find "${HOME}" -maxdepth 1 -name 'gtac-retroid-probe-*.log' | wc -l)
[[ "${help_before}" -eq "${help_after}" ]] || fail "--help wrote a log"
require_line /tmp/probe-help.txt "untested on device"
require_line /tmp/probe-help.txt "wayland-info"

set +e
bash scripts/probe.sh --fixture /no/such/probe-fixture >/tmp/probe-bad-fixture.txt 2>&1
bad_rc=$?
set -e
[[ "${bad_rc}" -eq 2 ]] || fail "--fixture with a missing directory should exit 2"

set +e
bash scripts/probe.sh --not-a-flag >/tmp/probe-bad-flag.txt 2>&1
bad_rc=$?
set -e
[[ "${bad_rc}" -eq 2 ]] || fail "an unknown argument should exit 2"

bash scripts/probe.sh --fixture tests/fixtures/probe/complete >/tmp/probe-complete.txt
log=$(sed -n 's/^log file: //p' /tmp/probe-complete.txt)
[[ -n "${log}" && -f "${log}" ]] || fail "complete fixture did not print a log path"
case ${log} in
  "${HOME}"/*) ;;
  *) fail "log is not under HOME: ${log}" ;;
esac
log_name=$(basename -- "${log}")
# shellcheck disable=SC2254 # the right-hand side is a filename pattern
[[ ${log_name} == gtac-retroid-probe-* ]] || fail "unexpected log name: ${log_name}"
cmp -s /tmp/probe-complete.txt "${log}" || fail "stdout and the log file differ"

require_line "${log}" "source: fixture tests/fixtures/probe/complete"
require_line "${log}" "PROBE_FIXTURE=1"
require_line "${log}" "Steam login and config files are left unread."
require_in_section "${log}" "===== /etc/os-release =====" "ID_LIKE=fedora"
require_in_section "${log}" "===== uname -m =====" "aarch64"
require_in_section "${log}" "===== getconf PAGE_SIZE =====" "4096"
require_in_section "${log}" "===== getent passwd =====" "queried: probeuser"
require_in_section "${log}" "===== getent passwd =====" "4242"
require_in_section "${log}" "===== XDG_SESSION_TYPE =====" "wayland"
require_in_section "${log}" "===== display mode =====" "wayland-info"
require_in_section "${log}" "===== display mode =====" "flags: current"
require_in_section "${log}" "===== display mode =====" "width: 1920"
require_in_section "${log}" "===== display mode =====" "height: 1080"
require_in_section "${log}" "===== vulkaninfo --summary =====" "VK_EXT_map_memory_placed"
require_in_section "${log}" "===== VK_EXT_map_memory_placed =====" "result: yes"
require_in_section "${log}" "===== inputplumber device 0 targets list =====" "inputplumber 0.0.0-fixture"
require_in_section "${log}" "===== inputplumber device 0 targets list =====" "xbox-elite"
require_in_section "${log}" "===== proton and fex =====" "/usr/bin/FEXInterpreter"
require_in_section "${log}" "===== proton and fex =====" "/usr/share/steam/compatibilitytools.d/proton-cachyos-11.0-arm64/proton"
require_in_section "${log}" "===== proton and fex =====" "/home/probeuser/.local/share/Steam/compatibilitytools.d/GE-Proton/proton"
require_in_section "${log}" "===== missing =====" "none"

if grep -F -q 'missing command:' "${log}"; then
  fail "complete fixture reported a missing command"
fi

live_user=$(id -un)
if [[ ${live_user} != "probeuser" ]]; then
  passwd_body=$(section_body "${log}" "===== getent passwd =====")
  if printf '%s\n' "${passwd_body}" | grep -F -q -e "${live_user}"; then
    fail "fixture passwd section contains the live user"
  fi
fi

live_machine=$(uname -m)
if [[ ${live_machine} != "aarch64" ]]; then
  uname_body=$(section_body "${log}" "===== uname -m =====")
  if printf '%s\n' "${uname_body}" | grep -F -q -x -e "${live_machine}"; then
    fail "fixture uname section contains the live machine"
  fi
fi

live_pretty=$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | head -n 1)
if [[ -n ${live_pretty} ]] && ! grep -F -q -e "${live_pretty}" tests/fixtures/probe/complete/os-release; then
  if grep -F -q -e "${live_pretty}" "${log}"; then
    fail "fixture log contains the live os-release pretty name"
  fi
fi

prev=0
while IFS= read -r header; do
  line=$(grep -n -F -e "${header}" "${log}" | head -n 1 | cut -d: -f1 || true)
  [[ -n ${line} ]] || fail "missing header ${header}"
  [[ ${line} -gt ${prev} ]] || fail "header out of order: ${header}"
  prev=${line}
done <<'EOF'
===== /etc/os-release =====
===== uname -m =====
===== getconf PAGE_SIZE =====
===== getent passwd =====
===== XDG_SESSION_TYPE =====
===== display mode =====
===== vulkaninfo --summary =====
===== VK_EXT_map_memory_placed =====
===== inputplumber device 0 targets list =====
===== proton and fex =====
===== missing =====
EOF

vulkan_tmp=$(mktemp -d)
cp -a tests/fixtures/probe/complete/. "${vulkan_tmp}/"
rm -f "${vulkan_tmp}/vulkaninfo-summary" "${vulkan_tmp}/vulkaninfo-extension"
set +e
bash scripts/probe.sh --fixture "${vulkan_tmp}" >/tmp/probe-missing-vulkan.txt
miss_rc=$?
set -e
[[ ${miss_rc} -ne 0 ]] || fail "missing vulkaninfo should exit non-zero"
miss_log=$(sed -n 's/^log file: //p' /tmp/probe-missing-vulkan.txt)
[[ -n ${miss_log} && -f ${miss_log} ]] || fail "missing-vulkan run did not print a log path"
require_line "${miss_log}" "missing command: vulkaninfo"
require_in_section "${miss_log}" "===== VK_EXT_map_memory_placed =====" "result: unknown"
require_in_section "${miss_log}" "===== uname -m =====" "aarch64"
require_in_section "${miss_log}" "===== getent passwd =====" "probeuser"
require_in_section "${miss_log}" "===== inputplumber device 0 targets list =====" "xbox-elite"
require_in_section "${miss_log}" "===== proton and fex =====" "FEXInterpreter"
require_in_section "${miss_log}" "===== display mode =====" "flags: current"
require_in_section "${miss_log}" "===== /etc/os-release =====" "PROBE_FIXTURE=1"

display_tmp=$(mktemp -d)
cp -a tests/fixtures/probe/complete/. "${display_tmp}/"
rm -f "${display_tmp}/wayland-info"
set +e
bash scripts/probe.sh --fixture "${display_tmp}" >/tmp/probe-missing-display.txt
display_rc=$?
set -e
[[ ${display_rc} -ne 0 ]] || fail "missing wayland-info should exit non-zero"
display_log=$(sed -n 's/^log file: //p' /tmp/probe-missing-display.txt)
[[ -n ${display_log} && -f ${display_log} ]] || fail "missing-display run did not print a log path"
require_line "${display_log}" "missing command: wayland-info"
require_in_section "${display_log}" "===== vulkaninfo --summary =====" "VK_EXT_map_memory_placed"
require_in_section "${display_log}" "===== VK_EXT_map_memory_placed =====" "result: yes"
require_in_section "${display_log}" "===== getent passwd =====" "4242"
require_in_section "${display_log}" "===== inputplumber device 0 targets list =====" "xbox-elite"

live_rc=0
bash scripts/probe.sh >/tmp/probe-live.txt || live_rc=$?
live_log=$(sed -n 's/^log file: //p' /tmp/probe-live.txt)
[[ -n ${live_log} && -f ${live_log} ]] || fail "live run did not write a log"
case ${live_log} in
  "${HOME}"/*) ;;
  *) fail "live log is not under HOME: ${live_log}" ;;
esac
require_line "${live_log}" "source: live"
require_in_section "${live_log}" "===== uname -m =====" "$(uname -m)"
require_in_section "${live_log}" "===== getconf PAGE_SIZE =====" "$(getconf PAGE_SIZE)"
require_in_section "${live_log}" "===== getent passwd =====" "queried: $(id -un)"
if grep -F -q "PROBE_FIXTURE=1" "${live_log}"; then
  fail "live log contains the fixture marker"
fi
for cmd in vulkaninfo inputplumber wayland-info; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    require_line "${live_log}" "missing command: ${cmd}"
  fi
done
if ! command -v vulkaninfo >/dev/null 2>&1 \
  || ! command -v inputplumber >/dev/null 2>&1 \
  || ! command -v wayland-info >/dev/null 2>&1; then
  [[ ${live_rc} -ne 0 ]] || fail "live run should exit non-zero when a command is missing"
fi
if grep -E -q 'config\.vdf|loginusers\.vdf|registry\.vdf' "${live_log}"; then
  fail "live log contains a Steam login or config filename"
fi

rm -rf "${vulkan_tmp}" "${display_tmp}"

device_log="tests/fixtures/probe/device-20261205.log"
[[ -f ${device_log} ]] || fail "device probe log is missing"
require_line "${device_log}" "===== /etc/os-release ====="
require_line "${device_log}" "aarch64"
require_line "${device_log}" "4096"
require_line "${device_log}" "/var/home/armada"
require_line "${device_log}" "name: DSI-1"
require_line "${device_log}" "width: 1080 px, height: 1920 px, refresh: 120.000 Hz"
require_line "${device_log}" "output_transform: 90°"
require_line "${device_log}" "scale: 2"
require_line "${device_log}" "physical_width: 120 mm, physical_height: 68 mm"
require_line "${device_log}" "Turnip Adreno (TM) 740"
require_line "${device_log}" "Mesa 26.3.0"
require_line "${device_log}" "result: yes"
require_line "${device_log}" "inputplumber 0.83.0"
require_line "${device_log}" "ds5-edge"
require_line "${device_log}" "/usr/bin/FEX"
require_line "${device_log}" "proton-cachyos-11.0-arm64"
require_in_section "${device_log}" "===== missing =====" "none"
if grep -E -q 'deviceUUID|driverUUID' "${device_log}"; then
  fail "device log still contains a Vulkan UUID line"
fi

socket_tmp=$(mktemp -d)
cp -a tests/fixtures/probe/complete/. "${socket_tmp}/"
printf 'wayland-1\n' >"${socket_tmp}/wayland-sockets"
bash scripts/probe.sh --fixture "${socket_tmp}" >/tmp/probe-socket-first.txt
socket_log=$(sed -n 's/^log file: //p' /tmp/probe-socket-first.txt)
require_line "${socket_log}" "WAYLAND_DISPLAY=wayland-1"
if grep -F -q 'WAYLAND_DISPLAY=(unset, wayland-info default)' "${socket_log}"; then
  fail "socket fixture still tried the default display first"
fi
rm -rf "${socket_tmp}"

fex_bin=$(mktemp -d)
fex_home=$(mktemp -d)
cat >"${fex_bin}/FEX" <<'EOF'
#!/bin/sh
printf 'fex-ran:%s\n' "$*" >>"${FEX_MARKER}"
exit 248
EOF
cat >"${fex_bin}/FEXServer" <<'EOF'
#!/bin/sh
if [ "$1" = "-v" ]; then
  printf 'FEX-Emu (fixture)\n'
  exit 0
fi
printf 'fexserver-ran:%s\n' "$*" >>"${FEX_MARKER}"
exit 1
EOF
chmod +x "${fex_bin}/FEX" "${fex_bin}/FEXServer"
fex_marker=$(mktemp)
: >"${fex_marker}"
HOME="${fex_home}" PATH="${fex_bin}:/usr/bin:/bin" FEX_MARKER="${fex_marker}" \
  bash scripts/probe.sh >/tmp/probe-fex-version.txt || true
fex_log=$(sed -n 's/^log file: //p' /tmp/probe-fex-version.txt)
require_line "${fex_log}" "version command: FEXServer -v"
require_line "${fex_log}" "FEX-Emu (fixture)"
if grep -F -q 'fex-ran:' "${fex_marker}"; then
  fail "probe executed FEX"
fi
if grep -F -q -- '--version' "${fex_log}"; then
  fail "probe log still records an FEX --version query"
fi
rm -rf "${fex_bin}" "${fex_home}"
rm -f "${fex_marker}"

if [[ -n ${GITHUB_ACTIONS:-} ]]; then
  dirty=$(git status --porcelain)
  if [[ -n ${dirty} ]]; then
    printf '%s\n' "${dirty}" >&2
    fail "work tree changed"
  fi
fi

printf 'probe-ci: ok\n'
