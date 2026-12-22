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
# 链接器只签名 Mach-O。整包再做 ad-hoc 签名并封存 Info.plist 与资源，否则下载后会被系统判为已损坏。
codesign --force --sign - QuotaBar.app
