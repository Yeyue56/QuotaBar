#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
rm -rf QuotaBar.app
mkdir -p QuotaBar.app/Contents/MacOS QuotaBar.app/Contents/Resources
cp "$BIN_DIR/QuotaBarApp" QuotaBar.app/Contents/MacOS/QuotaBarApp
cp Support/Info.plist QuotaBar.app/Contents/Info.plist
cp Support/AppIcon.icns QuotaBar.app/Contents/Resources/AppIcon.icns
chmod +x QuotaBar.app/Contents/MacOS/QuotaBarApp
