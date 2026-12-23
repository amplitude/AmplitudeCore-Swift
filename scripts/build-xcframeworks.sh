#!/usr/bin/env bash
# build-xcframeworks.sh <swift-create-xcframework binary>: build AmplitudeCore.zip and AmplitudeCoreNoUIKit.zip.
#
# Run scripts/ci/remove-binary-targets.sh first: swift-create-xcframework downloads the manifests' binaryTargets
# even with --skip-binary-targets, and a release's own zips don't exist until it is published.
set -euo pipefail

tool="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."

build() {
  "$tool" "$@" \
    --platform ios \
    --platform maccatalyst \
    --platform macos \
    --platform tvos \
    --platform watchos \
    --platform visionos \
    --stack-evolution \
    --xc-setting DEFINES_MODULE=1 \
    --xc-setting "LD_RUNPATH_SEARCH_PATHS=@executable_path/Frameworks @loader_path/Frameworks /usr/lib/swift" \
    --zip
}

build AmplitudeCore
build AmplitudeCoreNoUIKit --xc-setting AMPLITUDE_DISABLE_UIKIT=1
