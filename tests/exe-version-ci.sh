#!/usr/bin/env bash
# Fixture checks for scripts/exe-version.sh.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

fail() {
  printf 'exe-version-ci: %s\n' "$1" >&2
  exit 1
}

require_line() {
  local file=$1
  local text=$2
  if ! grep -F -q -e "${text}" "${file}"; then
    printf 'exe-version-ci: missing text in %s: %s\n' "${file}" "${text}" >&2
    exit 1
  fi
}

embedded=$(awk '
  $0 == "  cat <<'\''PY'\''" { started = 1; next }
  started && $0 == "PY" { exit }
  started { print }
' scripts/exe-version.sh)
py_file=$(cat scripts/exe_version.py)
if [[ ${embedded} != "${py_file}" ]]; then
  fail "embedded Python does not match scripts/exe_version.py"
fi

help_before=$(find "${HOME}" -maxdepth 1 -name 'gtac-retroid-exe-*.log' | wc -l)
bash scripts/exe-version.sh --help >/tmp/exe-help.txt
help_after=$(find "${HOME}" -maxdepth 1 -name 'gtac-retroid-exe-*.log' | wc -l)
[[ "${help_before}" -eq "${help_after}" ]] || fail "--help wrote a log"
require_line /tmp/exe-help.txt "not installed"
require_line /tmp/exe-help.txt "Python 3"

set +e
bash scripts/exe-version.sh --not-a-flag >/tmp/exe-bad.txt 2>&1
bad_rc=$?
set -e
[[ ${bad_rc} -eq 2 ]] || fail "unknown argument should exit 2"

bash scripts/exe-version.sh --fixture tests/fixtures/exe/installed >/tmp/exe-installed.txt
installed_log=$(sed -n 's/^log file: //p' /tmp/exe-installed.txt)
[[ -n ${installed_log} && -f ${installed_log} ]] || fail "installed fixture did not write a log"
case ${installed_log} in
  "${HOME}"/*) ;;
  *) fail "exe log is not under HOME: ${installed_log}" ;;
esac
cmp -s /tmp/exe-installed.txt "${installed_log}" || fail "stdout and the exe log differ"
require_line "${installed_log}" "parser: python3 standard library, PE version resource, no Wine"
require_line "${installed_log}" "app: 12210"
require_line "${installed_log}" "layout: complete-edition"
require_line "${installed_log}" "machine: PE32"
require_line "${installed_log}" "file version: 9.9.9.9"
require_line "${installed_log}" "layout: retail"
require_line "${installed_log}" "machine: PE32+"
require_line "${installed_log}" "file version: 8.8.8.8"
require_line "${installed_log}" "GTAIV/GTAIV.exe"
require_line "${installed_log}" "GTAIV/Retail/GTAIV.exe"
if grep -F -q 'SECRET_CONFIG_VDF_MARKER' "${installed_log}" \
  || grep -F -q 'SECRET_LOGINUSERS_VDF_MARKER' "${installed_log}"; then
  fail "exe log contains a Steam config fixture marker"
fi
if grep -F -q 'not installed' "${installed_log}"; then
  fail "installed fixture reported not installed"
fi

bash scripts/exe-version.sh --fixture tests/fixtures/exe/absent >/tmp/exe-absent.txt
absent_log=$(sed -n 's/^log file: //p' /tmp/exe-absent.txt)
require_line "${absent_log}" "not installed"
if grep -F -q 'file version:' "${absent_log}"; then
  fail "absent fixture printed a file version"
fi

empty_tmp=$(mktemp -d)
bash scripts/exe-version.sh --fixture "${empty_tmp}" >/tmp/exe-empty.txt
empty_log=$(sed -n 's/^log file: //p' /tmp/exe-empty.txt)
require_line "${empty_log}" "not installed"
rm -rf "${empty_tmp}"

printf 'exe-version-ci: ok\n'
