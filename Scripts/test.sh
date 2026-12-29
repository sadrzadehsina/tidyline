#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
developer="$(xcode-select -p)"
if [[ -d "$developer/Library/Developer/Frameworks/Testing.framework" ]]; then
    frameworks="$developer/Library/Developer/Frameworks"
    swift test --disable-xctest --enable-swift-testing -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays -Xswiftc -F -Xswiftc "$frameworks" \
        -Xswiftc -plugin-path -Xswiftc "$developer/usr/lib/swift/host/plugins/testing" \
        -Xlinker -rpath -Xlinker "$frameworks"
else
    swift test
fi
