#!/usr/bin/env bash
# commandline.txt resolution pin. No game files and no Proton.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'resolution-ci: %s\n' "$1" >&2
  exit 1
}

if ! command -v shellcheck >/dev/null 2>&1; then
  fail "shellcheck is not installed"
fi
shellcheck -x -P SCRIPTDIR scripts/gtac-launch.sh scripts/gtac-session.sh

# shellcheck source=scripts/gtac-launch.sh
source scripts/gtac-launch.sh

work=$(mktemp -d)
game=$work/game
mkdir -p "$game"

: >"$game/empty.txt"
ensure_resolution "$game/empty.txt"
printf '%s\n' '-width 1280' '-height 720' >"$work/expect-both.txt"
cmp -s "$game/empty.txt" "$work/expect-both.txt" || fail "empty file was not filled with both lines"
sum_empty=$(sha256sum "$game/empty.txt" | awk '{print $1}')
ensure_resolution "$game/empty.txt" >/tmp/resolution-second.txt
sum_empty2=$(sha256sum "$game/empty.txt" | awk '{print $1}')
[[ $sum_empty == "$sum_empty2" ]] || fail "second run changed the filled file"
if grep -q 'added' /tmp/resolution-second.txt; then
  fail "second run added a line"
fi

printf '%s\n' '-width 1280' >"$game/width-only.txt"
ensure_resolution "$game/width-only.txt" >/tmp/resolution-width.txt
cmp -s "$game/width-only.txt" "$work/expect-both.txt" || fail "width-only file did not gain height"
grep -F -q 'commandline.txt: added -height 720' /tmp/resolution-width.txt
if grep -q 'added -width' /tmp/resolution-width.txt; then
  fail "width-only file re-added width"
fi

printf '%s\n' '-width 1280' '-height 720' >"$game/both.txt"
sum_both=$(sha256sum "$game/both.txt" | awk '{print $1}')
ensure_resolution "$game/both.txt" >/tmp/resolution-both.txt
sum_both2=$(sha256sum "$game/both.txt" | awk '{print $1}')
[[ $sum_both == "$sum_both2" ]] || fail "both-present file changed"
if grep -q 'added' /tmp/resolution-both.txt; then
  fail "both-present file reported an add"
fi

printf '%s' 'existing' >"$game/nonewline.txt"
ensure_resolution "$game/nonewline.txt"
printf '%s\n' 'existing' '-width 1280' '-height 720' >"$work/expect-existing.txt"
cmp -s "$game/nonewline.txt" "$work/expect-existing.txt" || fail "file without a trailing newline was not repaired"
sum_nl=$(sha256sum "$game/nonewline.txt" | awk '{print $1}')
ensure_resolution "$game/nonewline.txt"
sum_nl2=$(sha256sum "$game/nonewline.txt" | awk '{print $1}')
[[ $sum_nl == "$sum_nl2" ]] || fail "second run changed the repaired file"

missing=$work/missing-game/GTAIV
ensure_resolution "$missing/commandline.txt"
if [[ -e $work/missing-game ]]; then
  fail "missing game dir was created"
fi

echo resolution-ok
