#!/bin/bash
# Builds dist/ScreenPen.app
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product ScreenPen
app=dist/ScreenPen.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Resources/Info.plist "$app/Contents/"
cp "$(swift build -c release --show-bin-path)/ScreenPen" "$app/Contents/MacOS/"
xattr -cr "$app" # Finder and iCloud attributes make codesign fail.
codesign --force --sign - "$app"
echo "Built $PWD/$app"
