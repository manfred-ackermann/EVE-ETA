#!/bin/zsh
# Regenerates Assets/AppIcon.icns from Scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
swift Scripts/make-icon.swift "$work/icon-1024.png"
set=$work/AppIcon.iconset
mkdir -p "$set"
for pt in 16 32 128 256 512; do
  sips -z $pt $pt "$work/icon-1024.png" --out "$set/icon_${pt}x${pt}.png" >/dev/null
  sips -z $((pt*2)) $((pt*2)) "$work/icon-1024.png" --out "$set/icon_${pt}x${pt}@2x.png" >/dev/null
done
mkdir -p Assets
iconutil -c icns "$set" -o Assets/AppIcon.icns
rm -rf "$work"
echo "Wrote Assets/AppIcon.icns"
