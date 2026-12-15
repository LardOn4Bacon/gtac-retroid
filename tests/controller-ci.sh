#!/usr/bin/env bash
# Controller profile schema, gtac-controller.sh behavior, and the installer.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'controller-ci: %s\n' "$1" >&2
  exit 1
}

require_log() {
  if ! grep -F -q -e "$1" "$LOG"; then
    printf 'controller-ci: log missing: %s\n' "$1" >&2
    exit 1
  fi
}

python3 - <<'PY'
import importlib.util
import json
import pathlib
import sys
import urllib.request

missing = []
for name in ("jsonschema", "yaml"):
    if importlib.util.find_spec(name) is None:
        missing.append(name)
if missing:
    sys.stderr.write("missing python modules: %s\n" % ", ".join(missing))
    sys.exit(1)

url = "https://raw.githubusercontent.com/ShadowBlip/InputPlumber/v0.83.0/rootfs/usr/share/inputplumber/schema/device_profile_v1.json"
schema = json.loads(urllib.request.urlopen(url, timeout=60).read().decode("utf-8"))
doc = __import__("yaml").safe_load(pathlib.Path("controller/inputplumber/gtac-gta4.yaml").read_text())
import jsonschema
jsonschema.validate(doc, schema)
assert doc["version"] == 1
assert doc["kind"] == "DeviceProfile"
buttons = [item["source_event"]["gamepad"]["button"] for item in doc["mapping"]]
assert buttons == ["LeftPaddle1", "RightPaddle1"]
print("schema-ok")
PY

work=$(mktemp -d)
mkdir -p "${work}/bin" "${work}/home" "${work}/state" "${work}/prev"
printf 'previous profile\n' >"${work}/prev/default.yaml"
printf '%s\n' 'path=/org/shadowblip/InputPlumber/devices/CompositeDevice0' 'name=Retroid Pocket 6' "profile=${work}/prev/default.yaml" >"${work}/bus.state"

cat >"${work}/bin/busctl" <<'EOF'
#!/bin/bash
state=${BUS_STATE:?}
if [[ -f ${state}.missing ]]; then
  exit 0
fi
args=("$@")
joined=" ${args[*]} "
if [[ $joined == *" tree "* ]]; then
  sed -n 's/^path=//p' "$state"
  exit 0
fi
if [[ $joined == *" get-property "* ]]; then
  prop=${args[-1]}
  if [[ $prop == Name ]]; then
    printf 's "%s"\n' "$(sed -n 's/^name=//p' "$state")"
  elif [[ $prop == ProfilePath ]]; then
    printf 's "%s"\n' "$(sed -n 's/^profile=//p' "$state")"
  else
    printf 's ""\n'
  fi
  exit 0
fi
if [[ $joined == *" LoadProfilePath "* ]]; then
  new=${args[-1]}
  sed -i "s|^profile=.*|profile=${new}|" "$state"
  exit 0
fi
printf 'busctl stub: unhandled: %s\n' "$*" >&2
exit 1
EOF
chmod +x "${work}/bin/busctl"
cat >"${work}/bin/systemd-run" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "${work}/bin/systemd-run"

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"
export BUS_STATE="${work}/bus.state"
export BUSCTL="${work}/bin/busctl"
export GTAC_CONTROLLER_PROFILE="${root}/controller/inputplumber/gtac-gta4.yaml"
export PATH="${work}/bin:${PATH}"
LOG=$XDG_STATE_HOME/gtac-retroid/controller.log
script=${root}/scripts/gtac-controller.sh

profile_now() { sed -n 's/^profile=//p' "$BUS_STATE"; }

"$script" load
[[ $(profile_now) == "$GTAC_CONTROLLER_PROFILE" ]] || fail "load did not switch profile"
saved=$(head -n 1 "$XDG_STATE_HOME/gtac-retroid/controller.prev-profile")
[[ $saved == "${work}/prev/default.yaml" ]] || fail "load did not save the previous path: $saved"
require_log "loaded $GTAC_CONTROLLER_PROFILE"

"$script" load
require_log "already active"
[[ $(profile_now) == "$GTAC_CONTROLLER_PROFILE" ]] || fail "second load changed the profile"

"$script" restore
[[ $(profile_now) == "${work}/prev/default.yaml" ]] || fail "restore did not put the saved path back"
require_log "restored ${work}/prev/default.yaml"
[[ ! -e $XDG_STATE_HOME/gtac-retroid/controller.prev-profile ]] || fail "restore left the saved path"

"$script" restore
require_log "ours not active"
[[ $(profile_now) == "${work}/prev/default.yaml" ]] || fail "second restore changed the profile"

touch "${BUS_STATE}.missing"
"$script" status
status_rc=$?
[[ $status_rc -eq 0 ]] || fail "missing device exited $status_rc"
require_log "inputplumber composite device not found"
rm -f "${BUS_STATE}.missing"

"$script" load
sleep 1 &
watch_pid=$!
"$script" watch "$watch_pid"
[[ $(profile_now) == "${work}/prev/default.yaml" ]] || fail "watch did not restore after the pid exited"
require_log "pid $watch_pid gone"

# Installer: dry-run writes nothing, second run leaves the files unchanged.
ihome=$(mktemp -d)
export HOME="${ihome}/home"
export XDG_STATE_HOME="${ihome}/state"
bash scripts/install-controller.sh --dry-run >"${ihome}/dry.txt"
grep -F -q 'dry-run: would install' "${ihome}/dry.txt"
grep -F -q 'warning: /usr/bin/inputplumber is missing' "${ihome}/dry.txt"
if [[ -d ${ihome}/home || -d ${ihome}/state ]]; then
  if find "${ihome}/home" "${ihome}/state" -type f 2>/dev/null | grep -q .; then
    fail "dry-run wrote a file"
  fi
fi
bash scripts/install-controller.sh >"${ihome}/once.txt"
yaml="${ihome}/home/.local/share/gtac-retroid/controller/gtac-gta4.yaml"
helper="${ihome}/home/.local/share/gtac-retroid/gtac-controller.sh"
launch="${ihome}/home/.local/share/gtac-retroid/gtac-launch.sh"
session="${ihome}/home/.local/share/gtac-retroid/gtac-session.sh"
native="${ihome}/home/.local/share/gtac-retroid/gtac-native.sh"
cmp -s controller/inputplumber/gtac-gta4.yaml "$yaml" || fail "installed profile differs"
cmp -s scripts/gtac-controller.sh "$helper" || fail "installed helper differs"
cmp -s scripts/gtac-launch.sh "$launch" || fail "installed launcher differs"
cmp -s scripts/gtac-session.sh "$session" || fail "installed session script differs"
cmp -s scripts/gtac-native.sh "$native" || fail "installed native wrapper differs"
[[ -x $helper && -x $launch && -x $session && -x $native ]] || fail "installed scripts are not executable"
sum1=$(sha256sum "$yaml" "$helper" "$launch" "$session" "$native" | sha256sum)
bash scripts/install-controller.sh >"${ihome}/twice.txt"
grep -F -q "unchanged: $yaml" "${ihome}/twice.txt"
grep -F -q "unchanged: $helper" "${ihome}/twice.txt"
grep -F -q "unchanged: $launch" "${ihome}/twice.txt"
grep -F -q "unchanged: $session" "${ihome}/twice.txt"
grep -F -q "unchanged: $native" "${ihome}/twice.txt"
sum2=$(sha256sum "$yaml" "$helper" "$launch" "$session" "$native" | sha256sum)
[[ $sum1 == "$sum2" ]] || fail "second install changed a file"
grep -F -q 'unchanged:' "${ihome}/state/gtac-retroid/install.log"
echo controller-ok
