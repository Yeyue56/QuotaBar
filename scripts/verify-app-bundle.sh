#!/bin/bash
# 发布和 CI 共用的应用包门槛。只接受未签名或链接器 ad-hoc 签名，拒绝 Developer ID。
set -euo pipefail

APP="${1:-QuotaBar.app}"
BIN="$APP/Contents/MacOS/QuotaBarApp"
PLIST="$APP/Contents/Info.plist"

test -x "$BIN"
test "$(plutil -extract CFBundleIdentifier raw "$PLIST")" = "dev.quotabar.mac"
test "$(plutil -extract CFBundleExecutable raw "$PLIST")" = "QuotaBarApp"
test "$(plutil -extract LSMinimumSystemVersion raw "$PLIST")" = "14.0"
BUILD="$(plutil -extract CFBundleVersion raw "$PLIST")"
if ! printf '%s\n' "$BUILD" | grep -Eq '^[1-9][0-9]*$'; then
  echo "CFBundleVersion must be a positive integer" >&2
  exit 1
fi
VERSION="$(plutil -extract CFBundleShortVersionString raw "$PLIST")"
if ! printf '%s\n' "$VERSION" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'; then
  echo "CFBundleShortVersionString must look like 1.2.3" >&2
  exit 1
fi

if plutil -extract NSAppTransportSecurity.NSAllowsArbitraryLoads raw "$PLIST" >/dev/null 2>&1; then
  echo "NSAllowsArbitraryLoads must stay unset" >&2
  exit 1
fi

file "$BIN" | grep -q 'Mach-O'
ARCHS="$(lipo -archs "$BIN")"
case "$ARCHS" in
  arm64|x86_64) ;;
  *)
    echo "expected one architecture, found: $ARCHS" >&2
    exit 1
    ;;
esac

DETAIL="$(codesign -dv "$BIN" 2>&1 || true)"
if printf '%s\n' "$DETAIL" | grep -q 'Authority='; then
  echo "refusing a developer-signed bundle" >&2
  exit 1
fi
if printf '%s\n' "$DETAIL" | grep -qi 'not signed'; then
  exit 0
fi
if printf '%s\n' "$DETAIL" | grep -q 'Signature=adhoc'; then
  exit 0
fi
echo "refusing a bundle with an unrecognized signature" >&2
exit 1
