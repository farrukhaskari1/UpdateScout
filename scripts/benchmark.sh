#!/bin/bash
# Run only live discovery, in a disposable source copy without notifications.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R Package.swift Sources Tests "$tmp/"
cp scripts/Benchmark.swift "$tmp/Tests/UpdateScoutTests/"
if [[ -d .build/verified-sparkle ]]; then
    mkdir -p "$tmp/.build"
    ditto .build/verified-sparkle "$tmp/.build/verified-sparkle"
fi
cd "$tmp"
sed -i '' -e 's/private func performScan/func performScan/' \
    -e 's/settings.lastScanDate = now/\/\/ benchmark/' \
    -e 's/^        notifyIfNeeded()/        \/\/ benchmark/' Sources/UpdateScout/Core/UpdateStore.swift
set --
if [[ -f Sources/ScoutCore/ScanCache.swift ]]; then
    if [[ -f Sources/UpdateScout/Core/ActivityLog.swift ]]; then
        sed -i '' 's/URL.applicationSupportDirectory/URL(fileURLWithPath: FileManager.default.currentDirectoryPath)/' Sources/UpdateScout/Core/ActivityLog.swift
    fi
    set -- -Xswiftc -DSCOUT_TIMINGS
    sed -i '' 's/URL.cachesDirectory/URL(fileURLWithPath: FileManager.default.currentDirectoryPath)/' Sources/ScoutCore/ScanCache.swift
fi
if grep -q 'actor Schedule' Sources/ScoutCore/Providers/AppleProviders.swift; then
    set -- "$@" -Xswiftc -DSCOUT_SCHEDULE
fi
SCOUT_BENCH=1 swift test -c release "$@" --filter liveBenchmark
