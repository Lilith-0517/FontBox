#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# CI only: if the build fails, push the log tail to a ci-debug-log branch
# so the failure is readable without Actions log access. Remove once green.
report_failure() {
  code=$?
  if [ "$code" -ne 0 ] && [ -n "${CI:-}" ]; then
    {
      echo "exit=$code"
      grep -E "error:|warning: .*error|BUILD FAILED|ld: |fatal error" build/xcodebuild.log 2>/dev/null | head -n 100
      echo "----- tail -----"
      tail -n 200 build/xcodebuild.log 2>/dev/null
    } > /tmp/build-failure.log || true
    git config user.email "ci@fontbox.local" || true
    git config user.name "fontbox-ci" || true
    git checkout --orphan ci-debug-log >/dev/null 2>&1 || true
    git rm -rf --cached . >/dev/null 2>&1 || true
    cp /tmp/build-failure.log build-failure.log || true
    git add build-failure.log >/dev/null 2>&1 || true
    git commit -m "ci failure log" >/dev/null 2>&1 || true
    git push -f origin ci-debug-log >/dev/null 2>&1 || true
  fi
  exit "$code"
}
trap report_failure EXIT

# Binary payloads (.hwx templates, libxpf.dylib, AppIcon) live in the repo
# as base64 text; decode them, then (re)generate the Xcode project.
python3 scripts/decode_vendor_binaries.py
python3 scripts/generate_xcodeproj.py

rm -rf build
mkdir -p build

# Debug + arm64e mirrors the upstream lara build that was verified on
# device (Eld3rly/lara-f2 v2.0.4-build124).
xcodebuild \
  -project FontBox.xcodeproj \
  -scheme FontBox \
  -configuration Debug \
  -sdk iphoneos \
  -arch arm64e \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="Config/FontBox.entitlements" \
  archive \
  -archivePath "$ROOT/build/FontBox.xcarchive" > "$ROOT/build/xcodebuild.log" 2>&1 || {
    tail -n 200 "$ROOT/build/xcodebuild.log" >&2
    exit 1
  }

APP_PATH="$ROOT/build/FontBox.xcarchive/Products/Applications/FontBox.app"
test -d "$APP_PATH"

mkdir -p "$ROOT/build/Payload"
cp -R "$APP_PATH" "$ROOT/build/Payload/FontBox.app"
rm -rf "$ROOT/build/Payload/FontBox.app/_CodeSignature"

if ! command -v ldid >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    brew install ldid
  else
    echo "ERROR: ldid not installed and brew unavailable" >&2
    exit 1
  fi
fi
# Inject the lara entitlements (ANE IOKit user clients etc.) into the
# main executable, same as upstream; SideStore re-signs on install.
ldid -SConfig/FontBox.entitlements "$ROOT/build/Payload/FontBox.app/FontBox"

(cd "$ROOT/build" && /usr/bin/zip -qry FontBox.ipa Payload)
unzip -t "$ROOT/build/FontBox.ipa" >/dev/null

echo "Built: $ROOT/build/FontBox.ipa"
shasum -a 256 "$ROOT/build/FontBox.ipa" | tee "$ROOT/build/FontBox.ipa.sha256"
