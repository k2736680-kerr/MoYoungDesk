#!/usr/bin/env bash
# Re-sign MoYoungDesk.app with the local "MoYoungDesk Developer" identity so
# TCC Screen Recording grants persist across rebuilds (stable designated requirement).
set -euo pipefail
APP="${1:-}"
IDENTITY="${MOYOUNG_CODESIGN_IDENTITY:-MoYoungDesk Developer}"
if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "usage: $0 /path/to/MoYoungDesk.app" >&2
  exit 1
fi
# Deep sign frameworks/dylibs first, then the bundle.
find "$APP/Contents/Frameworks" -type f \( -name '*.dylib' -o -name '*.so' -o -perm +111 \) 2>/dev/null \
  | while read -r f; do
      codesign --force --options runtime --timestamp=none -s "$IDENTITY" "$f" 2>/dev/null || \
      codesign --force --timestamp=none -s "$IDENTITY" "$f" || true
    done
# Sign nested bundles
find "$APP/Contents/Frameworks" -name '*.framework' -maxdepth 2 2>/dev/null | while read -r fw; do
  codesign --force --timestamp=none -s "$IDENTITY" "$fw" || true
done
codesign --force --deep --timestamp=none -s "$IDENTITY" "$APP"
codesign -dv --verbose=2 "$APP" 2>&1 | head -20
echo "Signed: $APP with $IDENTITY"
