#!/usr/bin/env bash
# A toolchain rpath makes an app load Swift libraries from the build machine's Xcode path.
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "::error::no xcframework zips given"
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

failed=0
for zip in "$@"; do
  dest="$tmp/$(basename "$zip" .zip)"
  unzip -qo "$zip" -d "$dest"
  found=0
  while IFS= read -r binary; do
    file "$binary" | grep -q Mach-O || continue
    found=$((found + 1))
    if otool -l "$binary" | grep -q '\.xctoolchain'; then
      echo "::error::toolchain rpath in ${binary#"$dest"/}"
      failed=1
    fi
  done < <(find "$dest" -type f -path '*.framework/*')
  if [ "$found" -eq 0 ]; then
    echo "::error::no Mach-O binaries found in $zip"
    failed=1
  else
    echo "$(basename "$zip"): checked $found binaries for toolchain rpaths"
  fi
done
exit "$failed"
