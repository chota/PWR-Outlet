#!/usr/bin/env bash
# Scan rendered receipt text, app strings, or a built app bundle for retired
# brand terms and pirate copy. Terms match the sibling-app scan. The only
# allowlisted brand string is the StoreFinder locator host. A strings line
# that is exactly "pulse" is an animation field name, not copy.
set -euo pipefail

if [[ $# -ne 1 || ! -e "$1" ]]; then
  echo "usage: scripts/brand_scan.sh <app-bundle-or-directory>" >&2
  exit 2
fi

root=$(cd "$1" && pwd)
python3 - "$root" << 'PY'
import os, plistlib, re, subprocess, sys

root = sys.argv[1]
host = "https://www.dominos.com/api/web-bff/graphql"
patterns = [
    ("brand", re.compile(r"domino", re.I)),
    ("brand", re.compile(r"\bpulse\b", re.I)),
    ("brand", re.compile(r"cheesy bread", re.I)),
    ("brand", re.compile(r"bread bites", re.I)),
    ("brand", re.compile(r"\bnoid\b", re.I)),
    ("brand", re.compile(r"dominoid", re.I)),
    ("brand", re.compile(r"delivery expert", re.I)),
    ("pirate", re.compile(r"pirate|ahoy|matey|doubloon|treasure", re.I)),
]
text_ext = {".plist", ".json", ".strings", ".loctable", ".txt", ".swift", ".md"}
hits = []
saw_host = False
scanned = 0
animation_symbols = 0

def consider(path, text):
    global saw_host, animation_symbols
    if host in text:
        saw_host = True
    for lineno, line in enumerate(text.splitlines() or [text], 1):
        visible = line.rstrip("\n")
        # Field name only. "Open in Pulse" and "Pulse 4.0" still fail.
        if visible.strip() == "pulse":
            animation_symbols += 1
            continue
        stripped = visible.replace(host, "")
        matched = [name for name, pattern in patterns if pattern.search(stripped)]
        if matched:
            hits.append((path, lineno, visible, matched))

def as_text(path):
    with open(path, "rb") as handle:
        data = handle.read()
    if data.startswith(b"bplist") or path.lower().endswith(".plist"):
        try:
            value = plistlib.loads(data)
            return plistlib.dumps(value, fmt=plistlib.FMT_XML).decode("utf-8", "replace")
        except Exception:
            return data.decode("utf-8", "replace")
    return data.decode("utf-8", "replace")

def strings_of(path):
    try:
        out = subprocess.run(["strings", "-a", "-n", "4", path], check=False, capture_output=True)
    except OSError as error:
        print(f"strings failed on {path}: {error}", file=sys.stderr)
        sys.exit(1)
    return out.stdout.decode("utf-8", "replace")

def is_mach_or_elf(path):
    try:
        described = subprocess.run(["file", "-b", path], check=False, capture_output=True, text=True).stdout.lower()
    except OSError:
        return False
    return "mach-o" in described or described.startswith("elf ") or " elf " in described

for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = [name for name in dirnames if name not in {".git", ".build"}]
    for name in filenames:
        path = os.path.join(dirpath, name)
        if not os.path.isfile(path):
            continue
        ext = os.path.splitext(name)[1].lower()
        if ext in text_ext or name.endswith(".plist"):
            # App Lead ruling: exclude only Sources/OutletCore/NetworkHosts.swift.
            normalized = path.replace("\\", "/")
            if normalized.endswith("/Sources/OutletCore/NetworkHosts.swift"):
                continue
            scanned += 1
            consider(path, as_text(path))
        elif ext == "" or is_mach_or_elf(path):
            # App executables have no extension. Image bytes are left alone so
            # compressed pixels are not mistaken for copy.
            scanned += 1
            consider(path, strings_of(path))

if hits:
    print("brand_scan: failed")
    for path, lineno, line, matched in hits:
        kind = ",".join(sorted(set(matched)))
        print(f"{path}:{lineno}: [{kind}] {line}")
    print(f"other hits: {len(hits)}")
    sys.exit(1)

print("brand_scan: passed")
print(f"files scanned: {scanned}")
print(f"allowlisted: {host}" if saw_host else "allowlisted host: not present")
print("other hits: 0")
print("pirate hits: 0")
if animation_symbols:
    print(f"animation symbol lines ignored: {animation_symbols}")
PY
