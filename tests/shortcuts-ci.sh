#!/usr/bin/env bash
# shortcuts.vdf merge and the install-shortcuts.sh dry-run / second run.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'shortcuts-ci: %s\n' "$1" >&2
  exit 1
}

assert_four_end_markers() {
  python3 - "$1" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
if len(data) < 5 or data[-4:] != b"\x08\x08\x08\x08" or data[-5:-4] == b"\x08":
    sys.stderr.write("expected exactly four trailing 0x08 bytes, got %r\n" % data[-8:])
    sys.exit(1)
PY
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

additions = [
    {"exe": "/opt/gtac-launch.sh", "name": "GTA Connected", "startdir": "/opt", "options": ""},
    {"exe": "/opt/gtac-connect.sh", "name": "GTA Connected (Quick Join)", "startdir": "/opt", "options": ""},
]
merged, report = vdf.merge_shortcuts(parsed, additions)
assert report["added"] == ["GTA Connected", "GTA Connected (Quick Join)"]
assert report["changed"] is True
names = []
exes = []
kept_time = None
for key, (kind, entry) in merged[0][1][1]:
    assert kind == "map"
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
    exes.append(vdf.normalize_exe(fields["Exe"]))
    if fields["AppName"] == "Keep Me":
        kept_time = fields["LastPlayTime"]
assert names == ["Keep Me", "GTA Connected", "GTA Connected (Quick Join)"]
assert "/bin/true" in exes
assert kept_time == 42
merged2, report2 = vdf.merge_shortcuts(merged, additions)
assert report2["added"] == []
assert report2["skipped"] == ["GTA Connected", "GTA Connected (Quick Join)"]
assert report2["changed"] is False
assert vdf.emit_map(merged2) == vdf.emit_map(merged)
filed = vdf.emit_file(items)
assert filed.endswith(b"\x08\x08\x08\x08")
assert filed[-5] != 0x08
assert vdf.parse_file(filed) == items
assert vdf.emit_file(vdf.parse_file(filed)) == filed
assert vdf.emit_file(vdf.parse_file(filed[:-1])) == filed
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
assert_four_end_markers "${work}/steam/userdata/1000/config/shortcuts.vdf"
printf 'grid\n' >"${work}/grid/gtac.png"
before=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')

export HOME="${work}/home"
export XDG_STATE_HOME="${work}/state"
bash scripts/install-shortcuts.sh --dry-run --steam-root "${work}/steam" --dest "${work}/share" \
  >"${work}/dry.txt"
grep -F -q 'dry-run: would install' "${work}/dry.txt"
grep -F -q 'dry-run: shortcuts file was not written' "${work}/dry.txt"
after=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
[[ $before == "$after" ]] || fail "dry-run changed shortcuts.vdf"
[[ ! -e ${work}/share/gtac-launch.sh ]] || fail "dry-run copied a script"

GTAC_GRID="${work}/grid" bash scripts/install-shortcuts.sh --steam-root "${work}/steam" --dest "${work}/share" \
  >"${work}/once.txt"
grep -F -q 'backup:' "${work}/once.txt"
[[ -x ${work}/share/gtac-launch.sh ]] || fail "launch script was not installed"
[[ -x ${work}/share/gtac-connect.sh ]] || fail "connect script was not installed"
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
names = []
exes = []
kept = None
for _key, (kind, entry) in items[0][1][1]:
    fields = {name: value for name, (_t, value) in entry}
    names.append(fields["AppName"])
    exes.append(vdf.normalize_exe(fields["Exe"]))
    if fields["AppName"] == "Keep Me":
        kept = fields["LastPlayTime"]
assert names == ["Keep Me", "GTA Connected", "GTA Connected (Quick Join)"], names
assert exes[0] == "/bin/true"
assert exes[1] == dest + "/gtac-launch.sh"
assert exes[2] == dest + "/gtac-connect.sh"
assert kept == 42
launch_id = vdf.shortcut_appid(dest + "/gtac-launch.sh", "GTA Connected")
grid = sys.argv[1].rsplit("/", 1)[0] + "/grid/%s.png" % launch_id
import os
assert os.path.isfile(grid), grid
data = open(sys.argv[1], "rb").read()
assert data.endswith(b"\x08\x08\x08\x08")
assert data[-5] != 0x08
PY
assert_four_end_markers "${work}/steam/userdata/1000/config/shortcuts.vdf"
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
PY
end=$(sha256sum "${work}/steam/userdata/1000/config/shortcuts.vdf" | awk '{print $1}')
[[ $mid == "$end" ]] || fail "second run rewrote shortcuts.vdf"
assert_four_end_markers "${work}/steam/userdata/1000/config/shortcuts.vdf"
mapfile -t backups < <(find "${work}/steam/userdata/1000/config" -maxdepth 1 -name 'shortcuts.vdf.bak-*')
[[ ${#backups[@]} -eq 1 ]] || fail "second run created another backup"

# A valid shortcuts.vdf ends with four 0x08 bytes. Adding the GTA Connected
# entries must keep that ending. A file that is already missing the final
# marker is repaired when a write happens. --dry-run and a second run that
# adds nothing leave the bytes alone.
python3 - <<'PY'
import json
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, "scripts")
import shortcuts_vdf as vdf

script = Path("scripts/shortcuts_vdf.py").resolve()
keep = [
    ("appid", ("i32", 99)),
    ("AppName", ("str", "Keep Me")),
    ("Exe", ("str", '"/bin/true"')),
    ("StartDir", ("str", '"/tmp"')),
    ("icon", ("str", "kept-icon")),
    ("ShortcutPath", ("str", "")),
    ("LaunchOptions", ("str", "")),
    ("IsHidden", ("i32", 0)),
    ("AllowDesktopConfig", ("i32", 1)),
    ("AllowOverlay", ("i32", 1)),
    ("OpenVR", ("i32", 0)),
    ("Devkit", ("i32", 0)),
    ("DevkitGameID", ("str", "0")),
    ("DevkitOverrideAppID", ("i32", 0)),
    ("LastPlayTime", ("i32", 42)),
    ("FlatpakAppID", ("str", "")),
    ("tags", ("map", [])),
]
items = [("shortcuts", ("map", [("0", ("map", keep))]))]
valid = vdf.emit_file(items)
assert valid.endswith(b"\x08\x08\x08\x08") and valid[-5] != 0x08
assert vdf.emit_file(vdf.parse_file(valid)) == valid
broken = valid[:-1]
assert broken.endswith(b"\x08\x08\x08") and not broken.endswith(b"\x08\x08\x08\x08")
assert vdf.emit_file(vdf.parse_file(broken)) == valid

additions = [
    {
        "exe": "/opt/gtac-retroid/gtac-launch.sh",
        "name": "GTA Connected",
        "startdir": "/opt/gtac-retroid",
        "options": "",
    },
    {
        "exe": "/opt/gtac-retroid/gtac-connect.sh",
        "name": "GTA Connected (Quick Join)",
        "startdir": "/opt/gtac-retroid",
        "options": "",
    },
    {
        "exe": "/opt/gtac-retroid/gtac-native.sh",
        "name": "GTA Connected (RP6 Launcher)",
        "startdir": "/opt/gtac-retroid",
        "options": "",
    },
]
added_names = [item["name"] for item in additions]


def merge(path, dry):
    cmd = [sys.executable, str(script), "merge", "--vdf", str(path)]
    if dry:
        cmd.append("--dry-run")
    proc = subprocess.run(
        cmd,
        input=json.dumps(additions),
        text=True,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr)
        sys.stderr.write(proc.stdout)
        raise SystemExit(proc.returncode)
    return json.loads(proc.stdout)


def names_and_kept(path):
    loaded = vdf.load_path(str(path))
    shortcuts = loaded[0][1][1]
    names = []
    kept_entry = None
    for key, (kind, entry) in shortcuts:
        assert kind == "map"
        fields = {name: value for name, (_kind, value) in entry}
        names.append(fields["AppName"])
        if key == "0":
            kept_entry = entry
    return names, kept_entry


def assert_four(path):
    data = path.read_bytes()
    assert data.endswith(b"\x08\x08\x08\x08") and data[-5] != 0x08, data[-8:]


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    target = root / "shortcuts.vdf"
    target.write_bytes(valid)
    before = target.read_bytes()
    report = merge(target, dry=True)
    assert report["changed"] is True
    assert report["added"] == added_names
    assert target.read_bytes() == before

    report = merge(target, dry=False)
    assert report["changed"] is True
    assert report["added"] == added_names
    assert_four(target)
    names, kept_entry = names_and_kept(target)
    assert names == ["Keep Me"] + added_names, names
    assert kept_entry == keep
    written = target.read_bytes()

    report = merge(target, dry=False)
    assert report["changed"] is False
    assert report["added"] == []
    assert report["skipped"] == added_names
    assert target.read_bytes() == written

    truncated = root / "truncated.vdf"
    truncated.write_bytes(broken)
    dry_before = truncated.read_bytes()
    report = merge(truncated, dry=True)
    assert report["changed"] is True
    assert truncated.read_bytes() == dry_before

    report = merge(truncated, dry=False)
    assert report["changed"] is True
    assert report["added"] == added_names
    assert_four(truncated)
    names, kept_entry = names_and_kept(truncated)
    assert names == ["Keep Me"] + added_names, names
    assert kept_entry == keep
    assert truncated.read_bytes() == written

    repaired = truncated.read_bytes()
    report = merge(truncated, dry=False)
    assert report["changed"] is False
    assert truncated.read_bytes() == repaired

    stale = root / "stale.vdf"
    stale.write_bytes(written[:-1])
    stale_before = stale.read_bytes()
    report = merge(stale, dry=False)
    assert report["changed"] is False
    assert report["added"] == []
    assert stale.read_bytes() == stale_before

print("end-marker-ok")
PY
echo shortcuts-ok
