#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

swift build -c release

APP_DIR="$ROOT_DIR/.build/release/nomospace.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$ROOT_DIR/.build/release/nomospace" "$MACOS_DIR/nomospace"
cp "$ROOT_DIR/Packaging/Info.plist" "$CONTENTS_DIR/Info.plist"

if [ -f "$ROOT_DIR/Packaging/nomospace.icns" ]; then
  cp "$ROOT_DIR/Packaging/nomospace.icns" "$RESOURCES_DIR/nomospace.icns"
else
  echo "warning: Packaging/nomospace.icns is missing; app bundle will use the default icon" >&2
fi

RESOURCE_BUNDLE="$ROOT_DIR/.build/release/nomospace_nomospace.bundle"
if [ ! -d "$RESOURCE_BUNDLE" ]; then
  echo "error: SwiftPM resource bundle was not built: $RESOURCE_BUNDLE" >&2
  exit 1
fi

# Ship only the resource payload, independent of SwiftPM's bundle layout.
PAYLOAD="$RESOURCE_BUNDLE"
if [[ -d "$PAYLOAD/Contents/Resources" ]]; then
  PAYLOAD="$PAYLOAD/Contents/Resources"
fi
DEST="$RESOURCES_DIR/nomospace_nomospace.bundle"
mkdir -p "$DEST"
cp "$PAYLOAD/storage-rules.json" "$PAYLOAD/nomospace-mark.png" "$DEST/"

if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
  codesign --force --timestamp --options runtime --sign "$DEVELOPER_ID_APPLICATION" "$APP_DIR"
  codesign -dv --verbose=2 "$APP_DIR" 2>&1 | grep '^Authority=Developer ID Application:'
else
  codesign --force --options runtime --sign - "$APP_DIR"
fi
codesign --verify --deep --strict "$APP_DIR"
"$MACOS_DIR/nomospace" --self-test
echo "$APP_DIR"
