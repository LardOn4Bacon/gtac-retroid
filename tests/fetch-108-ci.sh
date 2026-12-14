#!/usr/bin/env bash
# Fixture checks for scripts/fetch-108.sh. No Steam client and no game files.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'fetch-108-ci: %s\n' "$1" >&2
  exit 1
}

require_line() {
  local file=$1
  local text=$2
  if ! grep -F -q -e "${text}" "${file}"; then
    printf 'fetch-108-ci: missing text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

if grep -nE 'rm[[:space:]]+-rf|rm[[:space:]]+-r' scripts/fetch-108.sh; then
  fail "script deletes a tree"
fi

device_text=tests/fixtures/exe/device-20261206.txt
require_line "${device_text}" "path: /run/media/armada/SR256/steamapps/common/Grand Theft Auto IV/GTAIV/GTAIV.exe"
require_line "${device_text}" "layout: complete-edition"
require_line "${device_text}" "machine: PE32"
require_line "${device_text}" "file version: 1.2.0.59"

work=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${work}")
lib = root / "media" / "SR256"
depot = lib / "steamapps/content/app_12210/depot_12211/GTAIV"
ce = lib / "steamapps/common/Grand Theft Auto IV/GTAIV"
depot.mkdir(parents=True)
ce.mkdir(parents=True)
(depot / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
(ce / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 2, 0, 59)))
(ce / "KEEP_CE").write_text("complete-edition-marker\n")
(root / "libraryfolders.vdf").write_text(
    '"libraryfolders"\\n{\\n\\t"0"\\n\\t{\\n\\t\\t"path"\\t\\t"@FIXTURE@/media/SR256"\\n'
    '\\t\\t"apps"\\n\\t\\t{\\n\\t\\t\\t"12210"\\t\\t"1"\\n\\t\\t}\\n\\t}\\n}\\n'
)
PY

bash scripts/fetch-108.sh --fixture "${work}" >/tmp/fetch-default.txt
default_log=$(sed -n 's/^log file: //p' /tmp/fetch-default.txt)
[[ -n ${default_log} && -f ${default_log} ]] || fail "default run did not write a log"
require_line "${default_log}" "download_depot 12210 12211 7948020046445760716"
require_line "${default_log}" "not fetching"
require_line "${default_log}" "none confirmed"
if [[ -e ${work}/media/SR256/gtaiv-1080 ]]; then
  fail "default run created the destination"
fi
if grep -F -q 'steam://uninstall/12210' "${default_log}"; then
  fail "default run offered a Steam uninstall URL as a launch"
fi

bash scripts/fetch-108.sh --dry-run --fixture "${work}" >/tmp/fetch-dry.txt
require_line /tmp/fetch-dry.txt "download_depot 12210 12211 7948020046445760716"
require_line /tmp/fetch-dry.txt "dry-run: would copy"
require_line /tmp/fetch-dry.txt "gtaiv-1080"
require_line /tmp/fetch-dry.txt "dry-run: would not launch Steam"
require_line /tmp/fetch-dry.txt "dry-run: log file was not written"
if [[ -e ${work}/media/SR256/gtaiv-1080 ]]; then
  fail "dry-run created the destination"
fi

bash scripts/fetch-108.sh --fetch --fixture "${work}" >/tmp/fetch-ok.txt
ok_log=$(sed -n 's/^log file: //p' /tmp/fetch-ok.txt)
require_line "${ok_log}" "verified 1.0.8.0"
require_line "${ok_log}" "file version: 1.0.8.0" || true
require_line "${ok_log}" "depot file version: 1.0.8.0"
require_line "${ok_log}" "found depot (library):"
require_line "${ok_log}" "non-interactive: leaving Complete Edition in place"
[[ -f ${work}/media/SR256/gtaiv-1080/GTAIV/GTAIV.exe ]] || fail "verified copy missing"
[[ -f ${work}/media/SR256/steamapps/common/Grand\ Theft\ Auto\ IV/GTAIV/KEEP_CE ]] || fail "Complete Edition marker was removed"
python3 scripts/exe_version.py --file "${work}/media/SR256/gtaiv-1080/GTAIV/GTAIV.exe" >/tmp/fetch-verify.txt
require_line /tmp/fetch-verify.txt "machine: PE32"
require_line /tmp/fetch-verify.txt "file version: 1.0.8.0"
case ${work}/media/SR256/gtaiv-1080 in
  */steamapps/*) fail "destination is inside steamapps" ;;
esac

bash scripts/fetch-108.sh --fetch --fixture "${work}" >/tmp/fetch-again.txt
require_line /tmp/fetch-again.txt "nothing to copy"
require_line /tmp/fetch-again.txt "verified 1.0.8.0 already"

bash scripts/fetch-108.sh --fetch --remove-ce --fixture "${work}" >/tmp/fetch-remove.txt
require_line /tmp/fetch-remove.txt "steam://uninstall/12210"
require_line /tmp/fetch-remove.txt "not launching Steam"
require_line /tmp/fetch-remove.txt "does not delete the Complete Edition folder"
[[ -f ${work}/media/SR256/steamapps/common/Grand\ Theft\ Auto\ IV/GTAIV/GTAIV.exe ]] || fail "uninstall flag deleted the Complete Edition exe"

bad=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${bad}")
lib = root / "media" / "SR256"
depot = lib / "steamapps/content/app_12210/depot_12211/GTAIV"
ce = lib / "steamapps/common/Grand Theft Auto IV/GTAIV"
depot.mkdir(parents=True)
ce.mkdir(parents=True)
(depot / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 2, 0, 59)))
(ce / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 2, 0, 59)))
(root / "libraryfolders.vdf").write_text(
    '"libraryfolders"\\n{\\n\\t"0"\\n\\t{\\n\\t\\t"path"\\t\\t"@FIXTURE@/media/SR256"\\n'
    '\\t\\t"apps"\\n\\t\\t{\\n\\t\\t\\t"12210"\\t\\t"1"\\n\\t\\t}\\n\\t}\\n}\\n'
)
PY
set +e
bash scripts/fetch-108.sh --fetch --fixture "${bad}" >/tmp/fetch-bad.txt
bad_rc=$?
set -e
[[ ${bad_rc} -ne 0 ]] || fail "wrong depot version should fail"
require_line /tmp/fetch-bad.txt "expected 1.0.8.0"
require_line /tmp/fetch-bad.txt "1.2.0.59"
[[ ! -e ${bad}/media/SR256/gtaiv-1080 ]] || fail "wrong version was copied into the destination"
[[ -f ${bad}/media/SR256/steamapps/common/Grand\ Theft\ Auto\ IV/GTAIV/GTAIV.exe ]] || fail "wrong-version run removed Complete Edition"

set +e
bash scripts/fetch-108.sh --remove-ce --fixture "${bad}" >/tmp/fetch-early-remove.txt
early_rc=$?
set -e
[[ ${early_rc} -ne 0 ]] || fail "--remove-ce before a verified copy should fail"
require_line /tmp/fetch-early-remove.txt "refusing Steam uninstall"

replay=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${replay}")
lib = root / "library"
ce = lib / "steamapps/common/Grand Theft Auto IV/GTAIV"
ce.mkdir(parents=True)
(ce / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 2, 0, 59)))
(root / "libraryfolders.vdf").write_text(
    '"libraryfolders"\\n{\\n\\t"0"\\n\\t{\\n\\t\\t"path"\\t\\t"@FIXTURE@/library"\\n'
    '\\t\\t"apps"\\n\\t\\t{\\n\\t\\t\\t"12210"\\t\\t"1"\\n\\t\\t}\\n\\t}\\n}\\n'
)
PY
bash scripts/exe-version.sh --fixture "${replay}" >/tmp/exe-device-replay.txt
require_line /tmp/exe-device-replay.txt "layout: complete-edition"
require_line /tmp/exe-device-replay.txt "machine: PE32"
require_line /tmp/exe-device-replay.txt "file version: 1.2.0.59"

rt=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${rt}")
content = root / "steam-root/steamrtarm64/steamapps/content/app_12210/depot_12211/GTAIV"
content.mkdir(parents=True)
(content / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
(root / "libraryfolders.vdf").write_text(
    '"libraryfolders"\\n{\\n\\t"0"\\n\\t{\\n\\t\\t"path"\\t\\t"@FIXTURE@/media/SR256"\\n'
    '\\t\\t"apps"\\n\\t\\t{\\n\\t\\t\\t"12210"\\t\\t"1"\\n\\t\\t}\\n\\t}\\n}\\n'
)
(root / "media/SR256").mkdir(parents=True)
PY
bash scripts/fetch-108.sh --fetch --fixture "${rt}" >/tmp/fetch-rt.txt
require_line /tmp/fetch-rt.txt "found depot (steamrtarm64):"
require_line /tmp/fetch-rt.txt "verified 1.0.8.0"

state=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${state}")
content = root / "steam-root/steamrtarm64/steamapps/content/app_12210/depot_12211/GTAIV"
down = root / "steam-root/steamrtarm64/steamapps/downloading"
content.mkdir(parents=True)
down.mkdir(parents=True)
(content / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
(down / "state_12210_12211.patch").write_text("missing chunk\\n")
(root / "libraryfolders.vdf").write_text('"libraryfolders"\\n{\\n}\\n')
PY
set +e
GTAIV_108_DIR="${state}/out" bash scripts/fetch-108.sh --fetch --fixture "${state}" >/tmp/fetch-state.txt
state_rc=$?
set -e
[[ ${state_rc} -ne 0 ]] || fail "state file should mark the depot incomplete"
require_line /tmp/fetch-state.txt "state_12210_12211.patch"
require_line /tmp/fetch-state.txt "missing sentinel"
[[ ! -e ${state}/out/GTAIV ]] || fail "incomplete state file still copied"

short=$(mktemp -d)
python3 - <<PY
import importlib.util
from pathlib import Path
spec = importlib.util.spec_from_file_location("exe_version", "scripts/exe_version.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
root = Path("${short}")
depot = root / "media/SR256/steamapps/content/app_12210/depot_12211/GTAIV"
depot.mkdir(parents=True)
(depot / "GTAIV.exe").write_bytes(mod.build_pe("PE32", (1, 0, 8, 0)))
(root / "completeness.min").write_text("50 1\\n")
(root / "libraryfolders.vdf").write_text(
    '"libraryfolders"\\n{\\n\\t"0"\\n\\t{\\n\\t\\t"path"\\t\\t"@FIXTURE@/media/SR256"\\n'
    '\\t\\t"apps"\\n\\t\\t{\\n\\t\\t\\t"12210"\\t\\t"1"\\n\\t\\t}\\n\\t}\\n}\\n'
)
PY
set +e
bash scripts/fetch-108.sh --fetch --fixture "${short}" >/tmp/fetch-short.txt
short_rc=$?
set -e
[[ ${short_rc} -ne 0 ]] || fail "short file count should fail"
require_line /tmp/fetch-short.txt "depot looks incomplete"
[[ ! -e ${short}/media/SR256/gtaiv-1080 ]] || fail "incomplete depot was copied"

low=$(mktemp -d)
printf '1000\n' >"${low}/free-bytes"
printf '"libraryfolders"\n{\n}\n' >"${low}/libraryfolders.vdf"
set +e
bash scripts/fetch-108.sh --fixture "${low}" >/tmp/fetch-low.txt
low_rc=$?
set -e
[[ ${low_rc} -ne 0 ]] || fail "low free space should fail"
require_line /tmp/fetch-low.txt "under 16000000000 bytes free"
require_line /tmp/fetch-low.txt "ln -s"
if grep -F -q 'Paste this line into that console' /tmp/fetch-low.txt; then
  fail "low space still printed the download instructions"
fi

move=$(mktemp -d)
mkdir -p "${move}/steam-root/steamrtarm64/steamapps/content/keep"
printf 'payload\n' >"${move}/steam-root/steamrtarm64/steamapps/content/keep/file"
printf '"libraryfolders"\n{\n}\n' >"${move}/libraryfolders.vdf"
dest="${move}/sd/steamapps/content"
bash scripts/fetch-108.sh --fixture "${move}" --content-to "${dest}" >/tmp/fetch-move.txt
[[ -L ${move}/steam-root/steamrtarm64/steamapps/content ]] || fail "content was not symlinked"
[[ -f ${dest}/keep/file ]] || fail "content payload was not moved"
require_line /tmp/fetch-move.txt "linked "
bash scripts/fetch-108.sh --fixture "${move}" --content-to "${dest}" >/tmp/fetch-move-again.txt
require_line /tmp/fetch-move-again.txt "content symlink already points at"

rm -rf "${work}" "${bad}" "${replay}" "${rt}" "${state}" "${short}" "${low}" "${move}"
printf 'fetch-108-ci: ok\n'
