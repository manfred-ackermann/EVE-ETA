#!/bin/zsh
# Builds "EVE ETA.app" into ./build. Works with just the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --product EVEETA
BIN="$(swift build -c release --show-bin-path)/EVEETA"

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
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleIconFile</key><string>AppIcon</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"
