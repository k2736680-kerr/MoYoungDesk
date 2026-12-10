#!/usr/bin/env bash
# Copy the privileged `service` helper into MoYoungDesk.app and re-sign.
# Flutter debug/release builds do not embed this binary by themselves.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-}"
PROFILE="${2:-debug}"
if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "usage: $0 /path/to/MoYoungDesk.app [debug|release]" >&2
  exit 1
fi
SRC="$ROOT/target/$PROFILE/service"
if [[ ! -x "$SRC" ]]; then
  echo "missing $SRC — build with: cargo build --features flutter --bin service" >&2
  # fall back to whichever exists
  if [[ -x "$ROOT/target/debug/service" ]]; then
    SRC="$ROOT/target/debug/service"
  elif [[ -x "$ROOT/target/release/service" ]]; then
    SRC="$ROOT/target/release/service"
  else
    exit 1
  fi
fi
cp -f "$SRC" "$APP/Contents/MacOS/service"
chmod 755 "$APP/Contents/MacOS/service"
IDENTITY="${MOYOUNG_CODESIGN_IDENTITY:-MoYoungDesk Developer}"
if codesign -s "$IDENTITY" -f --timestamp=none "$APP/Contents/MacOS/service" 2>/dev/null; then
  :
else
  codesign -s - -f "$APP/Contents/MacOS/service" || true
fi
# Re-sign outer bundle if our helper exists
if [[ -x "$ROOT/tools/macos_resign_moyoungdesk.sh" ]]; then
  "$ROOT/tools/macos_resign_moyoungdesk.sh" "$APP" || true
  ENT="$ROOT/flutter/macos/Runner/DebugProfile.entitlements"
  if [[ -f "$ENT" ]]; then
    codesign --force --timestamp=none --entitlements "$ENT" -s "$IDENTITY" "$APP" 2>/dev/null || true
  fi
fi
echo "Packed service into $APP/Contents/MacOS/service"
ls -la "$APP/Contents/MacOS/service"
