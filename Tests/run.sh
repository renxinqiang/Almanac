#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -sdk "$(xcrun --show-sdk-path)" -target arm64-apple-macosx14.0 \
  -framework SwiftUI -framework EventKit \
  -o "$OUT/tests" \
  Tests/main.swift Sources/Lunar.swift Sources/CalendarGrid.swift Sources/Holidays.swift Sources/Meetings.swift Sources/CountdownStore.swift Sources/EventStore.swift
"$OUT/tests"
