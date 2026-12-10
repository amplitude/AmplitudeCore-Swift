#!/usr/bin/env bash
# Xcode sets minos to the SDK version when no deployment target reaches the build.
set -euo pipefail
shopt -s nullglob

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

failed=0
checked=0
for zip in "$@"; do
  dest="$tmp/$(basename "$zip" .zip)"
  unzip -qo "$zip" -d "$dest"
  for framework in "$dest"/*.xcframework/*/*.framework; do
    name="$(basename "$framework" .framework)"
    slice="$(basename "$(dirname "$framework")")"
    binary="$(find "$framework" -type f -name "$name" | head -1)"
    lowest=""
    sdk=""
    for arch in $(lipo -archs "$binary"); do
      read -r minos sdk < <(vtool -arch "$arch" -show-build "$binary" | awk '
        /cmd LC_VERSION_MIN/ { versionMin = 1 }
        $1 == "minos" { minos = $2 }
        versionMin && $1 == "version" && minos == "" { minos = $2 }
        $1 == "sdk" { sdk = $2 }
        END { print minos, sdk }')
      if [ -z "$lowest" ] || [ "$(printf '%s\n%s\n' "$minos" "$lowest" | sort -V | head -1)" = "$minos" ]; then
        lowest="$minos"
      fi
    done
    checked=$((checked + 1))
    if [ "$lowest" = "$sdk" ]; then
      echo "::error::$name $slice: minos $lowest equals SDK $sdk on every arch"
      failed=1
    else
      echo "$name $slice: lowest minos $lowest, SDK $sdk"
    fi
  done
done

if [ "$checked" -eq 0 ]; then
  echo "::error::no frameworks found in $*"
  exit 1
fi
exit "$failed"
