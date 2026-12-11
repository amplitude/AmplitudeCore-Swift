#!/usr/bin/env bash
# Usage: rezip-xcframework.sh <in.zip> <out.zip>
# Repackages a zipped xcframework so that identical contents always give an identical zip:
# sorts AvailableLibraries in the top-level Info.plist, pins every mtime, adds entries in
# byte order and drops extra fields (symlinks are stored as links). Prints the SHA-256.
set -euo pipefail
in="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
out="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
[[ ! -e "$out" ]] || { echo "rezip: $out exists" >&2; exit 1; }
tmp="$(mktemp -d)"
ditto -x -k "$in" "$tmp"
fw="$(cd "$tmp" && ls -d -- *.xcframework)"
[[ "$(printf '%s\n' "$fw" | wc -l)" -eq 1 ]] || { echo "rezip: expected one xcframework in $in" >&2; exit 1; }
python3 -I - "$tmp/$fw/Info.plist" <<'PY'
import plistlib, sys
p = sys.argv[1]
with open(p, "rb") as f:
    d = plistlib.load(f)
d["AvailableLibraries"].sort(key=lambda l: l["LibraryIdentifier"])
with open(p, "wb") as f:
    plistlib.dump(d, f, fmt=plistlib.FMT_XML, sort_keys=True)
PY
# zip stores DOS local time, so pin both the mtime and the zone.
export TZ=UTC
find "$tmp" -exec touch -h -t 200001010000 {} +
( cd "$tmp" && find "$fw" -print | LC_ALL=C sort | zip -X -y -q -@ "$out" )
shasum -a 256 "$out" | cut -d' ' -f1
