#!/bin/zsh
# Builds "EVE ETA.app" into ./build. Works with just the Xcode Command Line Tools.
#
# Optional environment:
#   VERSION=1.2.0      CFBundleShortVersionString (default 1.0)
#   BUILD_NUMBER=42    CFBundleVersion (default 1)
#   UNIVERSAL=1        build for Apple Silicon and Intel
#   SIGN_IDENTITY="Developer ID Application: …"   sign with hardened runtime instead of ad-hoc
set -euo pipefail
cd "$(dirname "$0")"

VERSION=${VERSION:-1.0}
BUILD_NUMBER=${BUILD_NUMBER:-1}
ARCH_FLAGS=()
[[ ${UNIVERSAL:-0} == 1 ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)

swift build -c release --product EVEETA "${ARCH_FLAGS[@]}"
BIN="$(swift build -c release --show-bin-path "${ARCH_FLAGS[@]}")/EVEETA"

APP="build/EVE ETA.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/EVEETA"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>EVE ETA</string>
    <key>CFBundleDisplayName</key><string>EVE ETA</string>
    <key>CFBundleIdentifier</key><string>local.eve-eta</string>
    <key>CFBundleExecutable</key><string>EVEETA</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) Manfred Ackermann. MIT License. EVE Online is a trademark of CCP hf.; not affiliated with CCP.</string>
</dict>
</plist>
PLIST

if [[ -n ${SIGN_IDENTITY:-} ]]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi
echo "Built $APP ($VERSION, build $BUILD_NUMBER, $(lipo -archs "$APP/Contents/MacOS/EVEETA"))"
