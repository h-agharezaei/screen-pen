#!/bin/bash
# Builds dist/ScreenPen.app
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product ScreenPen
app=dist/ScreenPen.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/ScreenPen" "$app/Contents/MacOS/"
xattr -cr "$app" # Finder and iCloud attributes make codesign fail.
# With a certificate of this name, macOS keeps the Screen Recording permission after a rebuild. See README.md.
identity="${SIGN_IDENTITY:-ScreenPen Dev}"
if security find-identity -p codesigning | grep -qF "\"$identity\""; then
  codesign --force --sign "$identity" "$app"
else
  codesign --force --sign - "$app"
fi
echo "Built $PWD/$app"
