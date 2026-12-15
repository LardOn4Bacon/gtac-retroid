#!/usr/bin/env bash
# shortcuts.vdf merge and the install-shortcuts.sh dry-run / second run.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'shortcuts-ci: %s\n' "$1" >&2
  exit 1
}

python3 - <<'PY'
import json
import struct
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf

appid = vdf.shortcut_appid("/tmp/game", "Keep Me")
assert appid & 0x80000000
again = vdf.shortcut_appid("/tmp/game", "Keep Me")
assert appid == again

items = [("shortcuts", ("map", [
    ("0", ("map", [
        ("AppName", ("str", "Keep Me")),
        ("Exe", ("str", '"/bin/true"')),
        ("LastPlayTime", ("i32", 42)),
        ("tags", ("map", [])),
    ])),
]))]
blob = vdf.emit_map(items)
parsed = vdf.parse_file(blob)
assert parsed == items

armada = "/usr/libexec/armada/armada-game-launch %command%"
additions = [
    {"exe": "/opt/gtac-launch.sh", "name": "GTA Connected", "startdir": "/opt", "options": ""},
    {"exe": "/opt/gtac-connect.sh", "name": "GTA Connected (Quick Join)", "startdir": "/opt", "options": ""},
    {"exe": "/opt/gtac-native.sh", "name": "GTA Connected (RP6 Launcher)", "startdir": "/opt", "options": armada},
]
merged, report = vdf.merge_shortcuts(parsed, additions)
assert report["added"] == ["GTA Connected", "GTA Connected (Quick Join)", "GTA Connected (RP6 Launcher)"]
assert report["changed"] is True
names = []
exes = []
kept_time = None
native_options = None
for key, (kind, entry) in merged[0][1][1]:
    assert kind == "map"
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
    exes.append(vdf.normalize_exe(fields["Exe"]))
    if fields["AppName"] == "Keep Me":
        kept_time = fields["LastPlayTime"]
    if fields["AppName"] == "GTA Connected (RP6 Launcher)":
        native_options = fields["LaunchOptions"]
assert names == ["Keep Me", "GTA Connected", "GTA Connected (Quick Join)", "GTA Connected (RP6 Launcher)"]
assert names.count("GTA Connected (RP6 Launcher)") == 1
assert "/bin/true" in exes
assert kept_time == 42
assert native_options == armada
merged2, report2 = vdf.merge_shortcuts(merged, additions)
assert report2["added"] == []
assert report2["skipped"] == ["GTA Connected", "GTA Connected (Quick Join)", "GTA Connected (RP6 Launcher)"]
assert report2["changed"] is False
assert vdf.emit_map(merged2) == vdf.emit_map(merged)
print("python-ok")
PY

work=$(mktemp -d)
mkdir -p "${work}/steam/userdata/1000/config" "${work}/share" "${work}/grid" "${work}/state" "${work}/home"
python3 - "${work}/steam/userdata/1000/config/shortcuts.vdf" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = [("shortcuts", ("map", [
    ("0", ("map", [
        ("AppName", ("str", "Keep Me")),
        ("Exe", ("str", '"/bin/true"')),
        ("LastPlayTime", ("i32", 42)),
        ("tags", ("map", [])),
    ])),
]))]
vdf.dump_path(items, sys.argv[1])
PY
printf 'grid\n' >"${work}/grid/gtac.png"
before=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"
bash scripts/install-shortcuts.sh --dry-run --steam-root "${work}/steam" --dest "${work}/share" \
  >"${work}/dry.txt"
grep -F -q 'dry-run: would install' "${work}/dry.txt"
grep -F -q 'gtac-native.sh' "${work}/dry.txt"
grep -F -q 'dry-run: shortcuts file was not written' "${work}/dry.txt"
after=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
[[ $before == "$after" ]] || fail "dry-run changed shortcuts.vdf"
[[ ! -e ${work}/share/gtac-launch.sh ]] || fail "dry-run copied a script"
[[ ! -e ${work}/share/gtac-native.sh ]] || fail "dry-run copied the native wrapper"

GTAC_GRID="${work}/grid" bash scripts/install-shortcuts.sh --steam-root "${work}/steam" --dest "${work}/share" \
  >"${work}/once.txt"
grep -F -q 'backup:' "${work}/once.txt"
[[ -x ${work}/share/gtac-launch.sh ]] || fail "launch script was not installed"
[[ -x ${work}/share/gtac-connect.sh ]] || fail "connect script was not installed"
[[ -x ${work}/share/gtac-native.sh ]] || fail "native wrapper was not installed"
[[ -f ${work}/share/gtac-session.sh ]] || fail "session script was not installed"
mapfile -t backups < <(find "${work}/steam/userdata/1000/config" -maxdepth 1 -name 'shortcuts.vdf.bak-*')
[[ ${#backups[@]} -eq 1 ]] || fail "expected one backup, found ${#backups[@]}"
python3 - "${backups[0]}" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
names = []
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
assert names == ["Keep Me"], names
PY
python3 - "${work}/steam/userdata/1000/config/shortcuts.vdf" "${work}/share" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
dest = sys.argv[2]
armada = "/usr/libexec/armada/armada-game-launch %command%"
names = []
exes = []
kept = None
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
    exes.append(vdf.normalize_exe(fields["Exe"]))
    if fields["AppName"] == "Keep Me":
        kept = fields["LastPlayTime"]
        continue
    assert fields["LaunchOptions"] == armada, fields
assert names == [
    "Keep Me",
    "GTA Connected",
    "GTA Connected (Quick Join)",
    "GTA Connected (RP6 Launcher)",
], names
assert names.count("GTA Connected (RP6 Launcher)") == 1
assert exes[0] == "/bin/true"
assert exes[1] == dest + "/gtac-launch.sh"
assert exes[2] == dest + "/gtac-connect.sh"
assert exes[3] == dest + "/gtac-native.sh"
assert kept == 42
launch_id = vdf.shortcut_appid(dest + "/gtac-launch.sh", "GTA Connected")
grid = sys.argv[1].rsplit("/", 1)[0] + "/grid/%s.png" % launch_id
import os
assert os.path.isfile(grid), grid
PY
mid=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
GTAC_GRID="${work}/grid" bash scripts/install-shortcuts.sh --steam-root "${work}/steam" --dest "${work}/share" \
  >"${work}/twice.txt"
grep -F -q 'script unchanged' "${work}/twice.txt"
grep -F -q 'GTA Connected (Quick Join)' "${work}/twice.txt"
python3 - "${work}/twice.txt" <<'PY'
import json, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text().splitlines()
report = None
for line in text:
    if line.startswith("{"):
        report = json.loads(line)
        break
assert report is not None
assert report["added"] == [], report
assert "GTA Connected" in report["skipped"]
assert "GTA Connected (Quick Join)" in report["skipped"]
assert "GTA Connected (RP6 Launcher)" in report["skipped"]
PY
end=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
[[ $mid == "$end" ]] || fail "second run rewrote shortcuts.vdf"
mapfile -t backups < <(find "${work}/steam/userdata/1000/config" -maxdepth 1 -name 'shortcuts.vdf.bak-*')
[[ ${#backups[@]} -eq 1 ]] || fail "second run created another backup"
python3 - "${work}/steam/userdata/1000/config/shortcuts.vdf" <<'PY'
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

# Rows that already exist keep their LaunchOptions and LastPlayTime.
# The native entry is added once and a second run does not rewrite the file.
kept=$(mktemp -d)
mkdir -p "${kept}/steam/userdata/1000/config" "${kept}/share"
python3 - "${kept}/steam/userdata/1000/config/shortcuts.vdf" "${kept}/share" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
dest = sys.argv[2]
armada = "/usr/libexec/armada/armada-game-launch %command%"
def row(exe, name, played):
    return ("map", [
        ("AppName", ("str", name)),
        ("Exe", ("str", '"%s"' % exe)),
        ("LaunchOptions", ("str", armada)),
        ("LastPlayTime", ("i32", played)),
        ("tags", ("map", [])),
    ])
items = [("shortcuts", ("map", [
    ("0", ("map", [
        ("AppName", ("str", "Keep Me")),
        ("Exe", ("str", '"/bin/true"')),
        ("LastPlayTime", ("i32", 42)),
        ("tags", ("map", [])),
    ])),
    ("1", row(dest + "/gtac-launch.sh", "GTA Connected", 7)),
    ("2", row(dest + "/gtac-connect.sh", "GTA Connected (Quick Join)", 8)),
]))]
vdf.dump_path(items, sys.argv[1])
PY
bash scripts/install-shortcuts.sh --steam-root "${kept}/steam" --dest "${kept}/share" >"${kept}/once.txt"
python3 - "${kept}/steam/userdata/1000/config/shortcuts.vdf" "${kept}/share" <<'PY'
import sys
sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf
items = vdf.load_path(sys.argv[1])
dest = sys.argv[2]
armada = "/usr/libexec/armada/armada-game-launch %command%"
rows = []
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    rows.append(fields)
names = [row["AppName"] for row in rows]
assert names.count("GTA Connected (RP6 Launcher)") == 1, names
assert names.count("GTA Connected") == 1, names
assert names.count("GTA Connected (Quick Join)") == 1, names
by_name = {row["AppName"]: row for row in rows}
assert by_name["Keep Me"]["LastPlayTime"] == 42
assert by_name["GTA Connected"]["LastPlayTime"] == 7
assert by_name["GTA Connected"]["LaunchOptions"] == armada
assert by_name["GTA Connected (Quick Join)"]["LastPlayTime"] == 8
assert by_name["GTA Connected (Quick Join)"]["LaunchOptions"] == armada
assert vdf.normalize_exe(by_name["GTA Connected (RP6 Launcher)"]["Exe"]) == dest + "/gtac-native.sh"
assert by_name["GTA Connected (RP6 Launcher)"]["LaunchOptions"] == armada
PY
kept_mid=$(sha256sum "${kept}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
bash scripts/install-shortcuts.sh --steam-root "${kept}/steam" --dest "${kept}/share" >"${kept}/twice.txt"
kept_end=$(sha256sum "${kept}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
[[ $kept_mid == "$kept_end" ]] || fail "second run rewrote an existing shortcuts.vdf"
python3 - "${kept}/steam/userdata/1000/config/shortcuts.vdf" <<'PY'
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
echo shortcuts-ok
