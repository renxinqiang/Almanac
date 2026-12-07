#!/bin/zsh
# 用法：Scripts/makeicns.sh <输出.icns> <SF Symbol 名> <起始色> <结束色>
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="$1"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swift -sdk "$(xcrun --show-sdk-path)" Scripts/makeicon.swift "$WORK/1024.png" "$2" "$3" "$4"
mkdir -p "$WORK/icon.iconset"
for spec in \
  "16 icon_16x16.png" "32 icon_16x16@2x.png" \
  "32 icon_32x32.png" "64 icon_32x32@2x.png" \
  "128 icon_128x128.png" "256 icon_128x128@2x.png" \
  "256 icon_256x256.png" "512 icon_256x256@2x.png" \
  "512 icon_512x512.png" "1024 icon_512x512@2x.png"
do
  set -- ${=spec}
  sips -z "$1" "$1" "$WORK/1024.png" --out "$WORK/icon.iconset/$2" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$OUT"
