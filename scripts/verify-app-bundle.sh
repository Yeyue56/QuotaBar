#!/bin/bash
# 发布和 CI 共用的应用包门槛。要求整包 ad-hoc 签名并封存资源，拒绝 Developer ID。
# 链接器只给 Mach-O 签名时，下载后的隔离检查会把应用判为已损坏。
set -euo pipefail

APP="${1:-QuotaBar.app}"
BIN="$APP/Contents/MacOS/QuotaBarApp"
PLIST="$APP/Contents/Info.plist"

if [ ! -x "$BIN" ]; then
  echo "executable bit missing: $BIN" >&2
  ls -l "$APP/Contents/MacOS" >&2 || true
  exit 1
fi

expect() {
  got="$(plutil -extract "$1" raw "$PLIST")"
  if [ "$got" != "$2" ]; then
    echo "$1 is $got, expected $2" >&2
    exit 1
  fi
}

expect CFBundleIdentifier dev.quotabar.mac
expect CFBundleExecutable QuotaBarApp
expect LSMinimumSystemVersion 14.0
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

if ! file "$BIN" | grep -q 'Mach-O'; then
  echo "executable is not Mach-O" >&2
  exit 1
fi
ARCHS="$(lipo -archs "$BIN")"
case "$ARCHS" in
  arm64|x86_64) ;;
  *)
    echo "expected one architecture, found: $ARCHS" >&2
    exit 1
    ;;
esac

DETAIL="$(codesign -dv --verbose=2 "$APP" 2>&1 || true)"
if printf '%s\n' "$DETAIL" | grep -q 'Authority='; then
  echo "refusing a developer-signed bundle" >&2
  exit 1
fi
if ! printf '%s\n' "$DETAIL" | grep -q 'Signature=adhoc'; then
  echo "bundle must be ad-hoc signed" >&2
  printf '%s\n' "$DETAIL" >&2
  exit 1
fi
if printf '%s\n' "$DETAIL" | grep -q 'Sealed Resources=none'; then
  echo "bundle resources are not sealed" >&2
  exit 1
fi
if printf '%s\n' "$DETAIL" | grep -q 'Info.plist=not bound'; then
  echo "Info.plist is not bound to the signature" >&2
  exit 1
fi
if [ ! -f "$APP/Contents/_CodeSignature/CodeResources" ]; then
  echo "CodeResources missing" >&2
  exit 1
fi
if ! codesign --verify --strict --verbose=2 "$APP" >/dev/null 2>&1; then
  echo "bundle signature is missing or does not seal the app" >&2
  codesign --verify --strict --verbose=2 "$APP" >&2 || true
  exit 1
fi
