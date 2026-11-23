#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/Users/stormtrooper/.gemini/antigravity/scratch/Kadmos"
DIST_DIR="$PROJECT_DIR/dist"
DERIVED_DIR="$PROJECT_DIR/.build/DerivedData"
APP_DIR="$DIST_DIR/Kadmos.app"
APPEX_REL="Contents/PlugIns/KadmosFinderSync.appex"
DMG_PATH="$DIST_DIR/Kadmos.dmg"

cd "$PROJECT_DIR"

echo "1) Running KadmosCore test suite..."
swift test

echo "2) Regenerating Kadmos.xcodeproj..."
python3 "$PROJECT_DIR/scripts/generate_xcodeproj.py"

echo "3) Building Release Kadmos.app (with embedded KadmosFinderSync.appex)..."
xcodebuild \
  -project "$PROJECT_DIR/Kadmos.xcodeproj" \
  -scheme "Kadmos" \
  -configuration Release \
  -derivedDataPath "$DERIVED_DIR" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

BUILT_APP="$DERIVED_DIR/Build/Products/Release/Kadmos.app"
if [ ! -d "$BUILT_APP" ]; then
  echo "Error: Built Kadmos.app not found at $BUILT_APP" >&2
  exit 1
fi
if [ ! -d "$BUILT_APP/$APPEX_REL" ]; then
  echo "Error: Embedded KadmosFinderSync.appex not found at $BUILT_APP/$APPEX_REL" >&2
  exit 1
fi

echo "4) Assembling dist/Kadmos.app..."
rm -rf "$APP_DIR"
mkdir -p "$DIST_DIR"
ditto "$BUILT_APP" "$APP_DIR"

echo "5) Signing inside-out with Hardened Runtime (--options runtime) and strict Profile A entitlements..."
SIGN_IDENTITY="${KADMOS_SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application:/ { print $2; exit }')"
fi
if [ -n "$SIGN_IDENTITY" ]; then
  echo "Using signing identity: $SIGN_IDENTITY"
  SIGN_FLAGS=(--force --options runtime --timestamp --sign "$SIGN_IDENTITY")
  DMG_SIGN_FLAGS=(--force --timestamp --sign "$SIGN_IDENTITY")
else
  echo "No Developer ID Application certificate found; falling back to ad-hoc signing."
  SIGN_FLAGS=(--force --options runtime --sign -)
  DMG_SIGN_FLAGS=()
fi

codesign "${SIGN_FLAGS[@]}" \
  --entitlements "$PROJECT_DIR/Config/KadmosFinderSync.entitlements" \
  "$APP_DIR/$APPEX_REL"

codesign "${SIGN_FLAGS[@]}" \
  --entitlements "$PROJECT_DIR/Config/Kadmos.entitlements" \
  "$APP_DIR"

echo "6) Verifying signatures, Hardened Runtime flags, and entitlements..."
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

APP_DV="$(codesign -dv --verbose=4 "$APP_DIR" 2>&1)"
APPEX_DV="$(codesign -dv --verbose=4 "$APP_DIR/$APPEX_REL" 2>&1)"
echo "$APP_DV" | grep -q "runtime" || { echo "Error: Hardened Runtime flag missing on Kadmos.app" >&2; exit 1; }
echo "$APPEX_DV" | grep -q "runtime" || { echo "Error: Hardened Runtime flag missing on KadmosFinderSync.appex" >&2; exit 1; }

echo "--- Kadmos.app entitlements ---"
codesign -d --entitlements - "$APP_DIR" 2>&1
echo "--- KadmosFinderSync.appex entitlements ---"
codesign -d --entitlements - "$APP_DIR/$APPEX_REL" 2>&1

echo "7) Creating dist/Kadmos.dmg with Kadmos K volume icon..."
STAGING_DIR="$(mktemp -d)"
RW_DMG="$(mktemp -u /tmp/Kadmos-rw-XXXXXX.dmg)"
MOUNT_POINT="$(mktemp -d /tmp/Kadmos-mount-XXXXXX)"
cleanup_dmg() {
  if mount | grep -q "$MOUNT_POINT"; then
    hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGING_DIR" "$RW_DMG" "$MOUNT_POINT"
}
trap cleanup_dmg EXIT

ditto "$APP_DIR" "$STAGING_DIR/Kadmos.app"
ln -s /Applications "$STAGING_DIR/Applications"
cp "$PROJECT_DIR/Assets/AppIcon.icns" "$STAGING_DIR/.VolumeIcon.icns"

hdiutil create -volname "Kadmos" -srcfolder "$STAGING_DIR" -ov -format UDRW "$RW_DMG" >/dev/null
hdiutil attach "$RW_DMG" -mountpoint "$MOUNT_POINT" -nobrowse -noverify >/dev/null
if command -v SetFile >/dev/null 2>&1; then
  SetFile -c icnC "$MOUNT_POINT/.VolumeIcon.icns"
  SetFile -a C "$MOUNT_POINT"
fi
hdiutil detach "$MOUNT_POINT" >/dev/null

rm -f "$DMG_PATH"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH" >/dev/null

if [ "${#DMG_SIGN_FLAGS[@]}" -gt 0 ]; then
  echo "8) Signing dist/Kadmos.dmg with Developer ID..."
  codesign "${DMG_SIGN_FLAGS[@]}" "$DMG_PATH"
  codesign --verify --verbose=2 "$DMG_PATH"
fi

echo "Done: $APP_DIR and $DMG_PATH"
