#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/Tidyline.app"
(cd Chrome && npm ci --include=dev && npm run build)
swift build -c release
mkdir -p "$app/Contents/"{MacOS,Resources,Helpers}
bin="$(swift build -c release --show-bin-path)"
cp "$bin/TidylineHost" "$app/Contents/Helpers/"
install -m 644 .build/checkouts/ZIPFoundation/LICENSE "$app/Contents/Resources/ZIPFoundation-LICENSE"
cp -Rf "$bin/ZIPFoundation_ZIPFoundation.bundle" "$app/Contents/Resources/"
codesign --force --sign "${TIDYLINE_SIGNING_IDENTITY:--}" "$app/Contents/Helpers/TidylineHost"
cp "$bin/Tidyline" "$app/Contents/MacOS/"
cp Assets/Info.plist "$app/Contents/"
swift Scripts/Icon.swift "$app/Contents/Resources"
iconutil -c icns .build/Tidyline.iconset -o "$app/Contents/Resources/Tidyline.icns"
codesign --force --sign "${TIDYLINE_SIGNING_IDENTITY:--}" "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
