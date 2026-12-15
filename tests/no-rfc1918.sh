#!/usr/bin/env bash
# Fail if a private LAN address is committed under scripts/ or in the docs.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "${root}"

python3 - <<'PY'
import re
import sys
from pathlib import Path

octet = r"(?:25[0-5]|2[0-4]\d|1?\d?\d)"
ten = "10" + r"(?:\." + octet + r"){3}"
lan = "192" + ".168" + r"(?:\." + octet + r"){2}"
seventeen = "172" + r"\.(?:1[6-9]|2\d|3[0-1])" + r"(?:\." + octet + r"){2}"
pattern = re.compile(r"\b(?:" + ten + "|" + lan + "|" + seventeen + r")\b")

def hits(text):
    return pattern.findall(text)

sample = "10" + ".1.2.3"
if not hits(sample):
    sys.stderr.write("scanner missed a constructed private address\n")
    sys.exit(1)
if hits("203.0.113.10:22000"):
    sys.stderr.write("scanner flagged the documentation address\n")
    sys.exit(1)

paths = [Path("README.md"), Path("PLATFORM.md")]
paths.extend(Path("scripts").rglob("*"))
paths.extend(Path("docs").rglob("*"))
paths.extend(Path("controller").rglob("*"))
paths.extend(Path(".").glob("*.md"))
bad = False
for path in paths:
    if not path.is_file():
        continue
    text = path.read_text(encoding="utf-8", errors="replace")
    found = hits(text)
    if found:
        bad = True
        sys.stderr.write("%s: %s\n" % (path, ", ".join(found)))
if bad:
    sys.exit(1)
print("rfc1918-ok")
PY
