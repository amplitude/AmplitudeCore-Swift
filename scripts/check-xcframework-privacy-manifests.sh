#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

root="$(cd "$(dirname "$0")/.." && pwd)"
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
    expected="$root/Sources/$name/PrivacyInfo.xcprivacy"
    count="$(find "$framework" -type f -name PrivacyInfo.xcprivacy | wc -l | tr -d ' ')"
    manifest="$(find "$framework" -type f -name PrivacyInfo.xcprivacy | head -1)"
    checked=$((checked + 1))
    if [ ! -f "$expected" ]; then
      echo "::error::$name $slice: no source manifest at Sources/$name/PrivacyInfo.xcprivacy"
      failed=1
    elif [ "$count" -ne 1 ]; then
      echo "::error::$name $slice: expected 1 PrivacyInfo.xcprivacy, found $count"
      failed=1
    elif ! cmp -s "$manifest" "$expected"; then
      echo "::error::$name $slice: PrivacyInfo.xcprivacy differs from Sources/$name/PrivacyInfo.xcprivacy"
      failed=1
    else
      echo "$name $slice: PrivacyInfo.xcprivacy matches Sources/$name/PrivacyInfo.xcprivacy"
    fi
  done
done

if [ "$checked" -eq 0 ]; then
  echo "::error::no frameworks found in $*"
  exit 1
fi
exit "$failed"
