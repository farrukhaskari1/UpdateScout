#!/bin/bash
# Prepare a signed release. Publication is a separate action.
set -euo pipefail
cd "$(dirname "$0")"
: "${DEVELOPER_ID_APPLICATION:?Developer ID Application certificate required}"
: "${NOTARY_PROFILE:?notarytool keychain profile required}"
: "${SPARKLE_PUBLIC_KEY:?Sparkle public key required}"
[[ "$DEVELOPER_ID_APPLICATION" == "Developer ID Application: "* ]] || exit 2
export UPDATE_SCOUT_DIST
UPDATE_SCOUT_DIST=$(mktemp -d)
./build.sh --universal --identity "$DEVELOPER_ID_APPLICATION"
app="$UPDATE_SCOUT_DIST/Update Scout.app"
zip="$UPDATE_SCOUT_DIST/UpdateScout.zip"
for arch in arm64 x86_64; do
  lipo "$app/Contents/MacOS/Update Scout" -verify_arch "$arch"
done
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$UPDATE_SCOUT_DIST/stapled.zip"
mv "$UPDATE_SCOUT_DIST/stapled.zip" "$zip"
signer=$(find .build -path '*/bin/sign_update' -type f -print -quit)
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  signature=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$signer" --ed-key-file - -p "$zip")
else
  signature=$("$signer" -p "$zip")
fi
swift scripts/verify-release.swift "$zip" "$SPARKLE_PUBLIC_KEY" "$signature"
python3 scripts/release-metadata.py "$UPDATE_SCOUT_DIST" "$signature"
mkdir -p dist
cp "$zip" "$UPDATE_SCOUT_DIST"/{appcast.xml,update-scout.rb} dist/
echo "Verified release files in dist"
