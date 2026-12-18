#!/bin/bash
# remove-binary-targets.sh: drop the prebuilt XCFramework products and binaryTargets from every manifest, in place.
#
# CI only; never commit the result. A release PR points the binaryTarget URLs at the release it is about to
# create, and xcodebuild downloads every binaryTarget of the root package while resolving it, so it fails with
# a 404 until that release is published. Tests and the API check only build the source targets.
set -euo pipefail
cd "$(dirname "$0")/../.."
shopt -s nullglob

for manifest in Package.swift Package@swift-*.swift; do
  perl -0pi -e '
    s/\n[ \t]*\.library\(\s*name:\s*"\w+Framework",\s*targets:\s*\["\w+Framework"\]\s*\),?//g;
    s/\n[ \t]*\.binaryTarget\([^()]*\),?//g;
  ' "$manifest"
  if grep -nE 'binaryTarget|Framework"' "$manifest"; then
    echo "::error::$manifest still declares a binary target or Framework product after the rewrite" >&2
    exit 1
  fi
done

swift package dump-package > /dev/null  # the manifest this toolchain selects still parses
echo "Removed the binary targets from: $(echo Package.swift Package@swift-*.swift)"
