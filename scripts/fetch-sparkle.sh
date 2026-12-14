#!/bin/bash
# Offline fallback when SwiftPM cannot fetch the binary artifact.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
stage=$(mktemp -d .build/sparkle.XXXXXXXX)
url=$(awk -F'"' '/url: .*Sparkle-for-Swift/ {print $2}' Package.swift)
checksum=$(awk -F'"' '/checksum: / {print $2}' Package.swift)
curl --fail --location --proto '=https' --retry 2 "$url" -o "$stage/archive.zip"
echo "$checksum  $stage/archive.zip" | shasum -a 256 -c -
ditto -x -k "$stage/archive.zip" "$stage/unpacked"
test ! -e .build/verified-sparkle
mv "$stage/unpacked" .build/verified-sparkle
