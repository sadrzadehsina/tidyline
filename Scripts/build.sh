#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/Tidyline.app"
swift build -c release
mkdir -p "$app/Contents/"{MacOS,Resources}
cp "$(swift build -c release --show-bin-path)/Tidyline" "$app/Contents/MacOS/"
cp Assets/Info.plist "$app/Contents/"
swift Scripts/Icon.swift
iconutil -c icns .build/Tidyline.iconset -o "$app/Contents/Resources/Tidyline.icns"
codesign --force --sign "${TIDYLINE_SIGNING_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
