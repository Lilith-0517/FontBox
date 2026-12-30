#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 scripts/generate_xcodeproj.py

rm -rf build
mkdir -p build

xcodebuild \
  -project FontBox.xcodeproj \
  -scheme FontBox \
  -configuration Release \
  -sdk iphoneos \
  -arch arm64 \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  archive \
  -archivePath "$ROOT/build/FontBox.xcarchive" > "$ROOT/build/xcodebuild.log" 2>&1

APP_PATH="$ROOT/build/FontBox.xcarchive/Products/Applications/FontBox.app"
test -d "$APP_PATH"

mkdir -p "$ROOT/build/Payload"
cp -R "$APP_PATH" "$ROOT/build/Payload/FontBox.app"
rm -rf "$ROOT/build/Payload/FontBox.app/_CodeSignature"
/usr/bin/codesign -f -s - "$ROOT/build/Payload/FontBox.app/FontBox"
(cd "$ROOT/build" && /usr/bin/zip -qry FontBox.ipa Payload)
unzip -t "$ROOT/build/FontBox.ipa" >/dev/null

echo "Built: $ROOT/build/FontBox.ipa"
shasum -a 256 "$ROOT/build/FontBox.ipa"
