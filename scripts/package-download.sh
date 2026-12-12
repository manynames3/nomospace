#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PACKAGE_OUTPUT="$(scripts/package-app.sh)"
printf '%s\n' "$PACKAGE_OUTPUT"
APP_PATH="$(printf '%s\n' "$PACKAGE_OUTPUT" | tail -n 1)"
DIST_DIR="$ROOT_DIR/.build/dist"
ZIP_PATH="$DIST_DIR/nomospace-evaluation.zip"

mkdir -p "$DIST_DIR"
SUBMISSION=""
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  : "${DEVELOPER_ID_APPLICATION:?Notarization requires a Developer ID Application identity}"
  SUBMISSION="$(mktemp -d)"
  trap 'rm -rf "$SUBMISSION"' EXIT
  ditto -c -k --norsrc --keepParent "$APP_PATH" "$SUBMISSION/submit.zip"
  xcrun notarytool submit "$SUBMISSION/submit.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP_PATH"
  xcrun stapler validate "$APP_PATH"
  spctl --assess --type execute --verbose "$APP_PATH"
fi

ditto -c -k --norsrc --keepParent "$APP_PATH" "$ZIP_PATH"

CHECK_DIR="$(mktemp -d)"
trap 'rm -rf "$CHECK_DIR" ${SUBMISSION:+"$SUBMISSION"}' EXIT
ditto -x -k "$ZIP_PATH" "$CHECK_DIR"
cd "$CHECK_DIR"
codesign --verify --deep --strict nomospace.app
./nomospace.app/Contents/MacOS/nomospace --self-test
echo "$ZIP_PATH"
