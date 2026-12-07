#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

SDK="$(xcrun --show-sdk-path)"
APP="Almanac.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/holidays"

swiftc -parse-as-library -O -sdk "$SDK" -target arm64-apple-macosx14.0 \
  -framework SwiftUI -framework AppKit -framework EventKit -framework ServiceManagement \
  -o "$APP/Contents/MacOS/Almanac" \
  Sources/*.swift

cp Resources/holidays/*.json "$APP/Contents/Resources/holidays/"
Scripts/makeicns.sh "$APP/Contents/Resources/AppIcon.icns" calendar "#E84C3D" "#B8292F"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null
echo "built $(pwd)/$APP"
