#!/usr/bin/env bash
# The launcher and Quick Join scripts, with stand-in Proton files. No gamescope binary.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'gtac-launch-ci: %s\n' "$1" >&2
  exit 1
}

work=$(mktemp -d)
mkdir -p \
  "${work}/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected" \
  "${work}/proton/files/bin-arm64" \
  "${work}/state" \
  "${work}/home" \
  "${work}/bin" \
  "${work}/config/gtac-retroid"
touch "${work}/proton/proton"
touch "${work}/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected/Launcher.exe"
cat >"${work}/slr" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >>"$GTAC_RECORD"
exit 0
EOF
chmod +x "${work}/slr"
cat >"${work}/bin/gamescope" <<'EOF'
#!/bin/sh
printf 'wrapped\n' >>"$GTAC_RECORD"
while [ $# -gt 0 ] && [ "$1" != "--" ]; do
  shift
done
shift
exec "$@"
EOF
chmod +x "${work}/bin/gamescope"

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"
export PATH="${work}/bin:${PATH}"
export GTAC_RECORD="${work}/record"
export GTAC_PFX="${work}/pfx-root"
mkdir -p "${work}/pfx-root"
# The launcher dir is passed explicitly so the stand-in tree is used.
export GTAC_LAUNCHER_DIR="${work}/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"
export GTAC_PROTON="${work}/proton"
export GTAC_SLR="${work}/slr"
export GTAC_STEAMROOT="${work}/steam"
export GTAC_LIBRARY="${work}/library"
export GTAC_WINESERVER="${work}/proton/files/bin-arm64/wineserver"
mkdir -p "${work}/steam" "${work}/library"
unset GAMESCOPE_WAYLAND_DISPLAY || true
unset SteamGameId || true

# Default prefix is the library root plus /gtac/prefix, not Steam compatdata.
saved_pfx=${GTAC_PFX}
saved_library=${GTAC_LIBRARY}
unset GTAC_PFX GTAC_LIBRARY
# shellcheck source=scripts/gtac-session.sh
. "${root}/scripts/gtac-session.sh"
gtac_session_defaults
default_pfx=$PFX
[[ ${default_pfx} == /run/media/armada/SR256/gtac/prefix ]] || fail "default prefix is ${default_pfx}"
if [[ ${default_pfx} == *compatdata/12210* ]]; then
  fail "default prefix still contains compatdata/12210"
fi
GTAC_LIBRARY="${work}/library"
GTAC_PFX="${work}/override-prefix"
gtac_session_defaults
[[ ${PFX} == "${work}/override-prefix" ]] || fail "GTAC_PFX did not override the default prefix"
unset GTAC_PFX
GTAC_LIBRARY="${work}/library"
gtac_session_defaults
[[ ${PFX} == "${work}/library/gtac/prefix" ]] || fail "library-derived prefix is ${PFX}"
export GTAC_PFX="${saved_pfx}"
export GTAC_LIBRARY="${saved_library}"
export GTAC_LAUNCHER_DIR="${work}/pfx/drive_c/users/steamuser/AppData/Local/Jack's Mini Network/Grand Theft Auto Connected"

: >"$GTAC_RECORD"
bash scripts/gtac-launch.sh
grep -F -q 'wrapped' "$GTAC_RECORD"
grep -F -q -- '--verb=waitforexitandrun' "$GTAC_RECORD"
grep -F -q 'Launcher.exe' "$GTAC_RECORD"
grep -R -F -q 'desktop mode: wrapping in gamescope' "${work}/state/gtac-retroid"
grep -R -F -q 'SteamGameId=12210' "${work}/state/gtac-retroid"

: >"$GTAC_RECORD"
export GAMESCOPE_WAYLAND_DISPLAY=gamescope-0
export SteamGameId=4242
bash scripts/gtac-launch.sh /iv /connect 203.0.113.10:22000
if grep -F -q 'wrapped' "$GTAC_RECORD"; then
  fail "game mode nested gamescope"
fi
grep -F -q '/iv' "$GTAC_RECORD"
grep -F -q '/connect' "$GTAC_RECORD"
grep -F -q '203.0.113.10:22000' "$GTAC_RECORD"
grep -R -F -q 'SteamGameId=4242' "${work}/state/gtac-retroid"

# Native wrapper: same gamescope split, then the RP6 binary instead of Launcher.exe.
native_dir=${work}/native
mkdir -p "${native_dir}"
install -m 0755 scripts/gtac-session.sh scripts/gtac-native.sh "${native_dir}/"
cat >"${native_dir}/gtac-controller.sh" <<'EOF'
#!/bin/sh
printf '%s\n' "$1" >>"$GTAC_CTL_LOG"
exit 0
EOF
chmod +x "${native_dir}/gtac-controller.sh"
cat >"${native_dir}/gtac-rp6-launcher" <<'EOF'
#!/bin/sh
printf 'native-start\n' >>"$GTAC_RECORD"
printf 'SteamGameId=%s\n' "${SteamGameId:-}" >>"$GTAC_RECORD"
exit 0
EOF
chmod +x "${native_dir}/gtac-rp6-launcher"
export GTAC_CTL_LOG="${work}/ctl-log"
unset GAMESCOPE_WAYLAND_DISPLAY || true
unset SteamGameId || true
unset GTAC_INNER || true
: >"$GTAC_RECORD"
: >"$GTAC_CTL_LOG"
bash "${native_dir}/gtac-native.sh"
grep -F -q 'wrapped' "$GTAC_RECORD"
grep -F -q 'native-start' "$GTAC_RECORD"
grep -F -q 'SteamGameId=12210' "$GTAC_RECORD"
grep -F -q 'load' "$GTAC_CTL_LOG"
grep -F -q 'restore' "$GTAC_CTL_LOG"
grep -R -F -q 'desktop mode: wrapping in gamescope' "${work}/state/gtac-retroid"
grep -R -F -q 'starting: gtac-rp6-launcher' "${work}/state/gtac-retroid"

: >"$GTAC_RECORD"
: >"$GTAC_CTL_LOG"
export GAMESCOPE_WAYLAND_DISPLAY=gamescope-0
export SteamGameId=4242
bash "${native_dir}/gtac-native.sh"
if grep -F -q 'wrapped' "$GTAC_RECORD"; then
  fail "native game mode nested gamescope"
fi
grep -F -q 'native-start' "$GTAC_RECORD"
grep -F -q 'SteamGameId=4242' "$GTAC_RECORD"
grep -R -F -q 'game mode: Steam'"'"'s gamescope is running, not nesting' "${work}/state/gtac-retroid"

missing_dir=${work}/missing-native
mkdir -p "${missing_dir}"
install -m 0755 scripts/gtac-session.sh scripts/gtac-native.sh "${missing_dir}/"
unset GAMESCOPE_WAYLAND_DISPLAY || true
unset SteamGameId || true
record_before=$(wc -c <"$GTAC_RECORD")
set +e
bash "${missing_dir}/gtac-native.sh" >"${work}/missing-native-out.txt"
missing_rc=$?
set -e
[[ $missing_rc -ne 0 ]] || fail "missing native binary should exit non-zero"
record_after=$(wc -c <"$GTAC_RECORD")
[[ $record_before == "$record_after" ]] || fail "missing native binary started gamescope"
grep -R -l -F 'missing native launcher:' "${work}/state/gtac-retroid"/native-*.log >/dev/null
grep -R -F -q 'gtac-rp6-launcher is not installed' "${work}/state/gtac-retroid"/native-*.log

install -m 0755 scripts/gtac-connect.sh "${work}/bin/gtac-connect.sh"
cat >"${work}/bin/gtac-launch.sh" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >"$GTAC_CONNECT_OUT"
exit 0
EOF
chmod +x "${work}/bin/gtac-launch.sh"
export XDG_CONFIG_HOME="${work}/config-home"
export GTAC_CONNECT_OUT="${work}/connect-out"
mkdir -p "$XDG_CONFIG_HOME"
bash "${work}/bin/gtac-connect.sh" >"${work}/connect-msg.txt" && fail "empty server file should exit non-zero" || true
[[ -s ${XDG_CONFIG_HOME}/gtac-retroid/server ]] || fail "example server file was not written"
grep -F -q '203.0.113.10:22000' "${XDG_CONFIG_HOME}/gtac-retroid/server"
grep -F -q 'No server is set' "${work}/connect-msg.txt"
if [[ -e $GTAC_CONNECT_OUT ]]; then
  fail "empty server file started the launcher"
fi
printf '# comment only\n' >"${XDG_CONFIG_HOME}/gtac-retroid/server"
bash "${work}/bin/gtac-connect.sh" >"${work}/connect-msg2.txt" && fail "comment-only server file should exit non-zero" || true
grep -F -q 'No server is set' "${work}/connect-msg2.txt"
printf '203.0.113.10:22000\n' >"${XDG_CONFIG_HOME}/gtac-retroid/server"
bash "${work}/bin/gtac-connect.sh"
grep -F -q '/iv' "$GTAC_CONNECT_OUT"
grep -F -q '/connect' "$GTAC_CONNECT_OUT"
grep -F -q '203.0.113.10:22000' "$GTAC_CONNECT_OUT"
echo launch-ok
