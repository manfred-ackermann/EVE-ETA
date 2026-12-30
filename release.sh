#!/bin/zsh
# Packages a release: dist/EVE-ETA-<version>.dmg (universal app + Applications shortcut).
#
# Usage: ./release.sh [version]
#   version defaults to the latest git tag (without a leading "v"), else 1.0.0.
#
# Optional, for Gatekeeper-friendly releases (needs an Apple Developer account):
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE=<profile saved with `xcrun notarytool store-credentials`>
set -euo pipefail
cd "$(dirname "$0")"

VERSION=${1:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-1.0.0}
BUILD_NUMBER=$(git rev-list --count HEAD 2>/dev/null || echo 1)

VERSION=$VERSION BUILD_NUMBER=$BUILD_NUMBER UNIVERSAL=1 ./build-app.sh

APP="build/EVE ETA.app"
DMG="dist/EVE-ETA-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

ditto "$APP" "$STAGE/EVE ETA.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p dist
rm -f "$DMG"
hdiutil create -quiet -volname "EVE ETA $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"

if [[ -n ${SIGN_IDENTITY:-} ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
    if [[ -n ${NOTARY_PROFILE:-} ]]; then
        xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG"
    fi
fi

echo
echo "Release: $DMG ($(du -h "$DMG" | cut -f1))"
echo "SHA-256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
