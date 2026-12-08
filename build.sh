#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="${AIQUOTA_BUILD_DIR:-/Volumes/suneast/CodexBuild/AIQuotaWidget}"
if [[ ! -w /Volumes/suneast && -z "${AIQUOTA_BUILD_DIR:-}" ]]; then
  BUILD="${TMPDIR:-/tmp}/AIQuotaWidget-build"
fi
APP="$ROOT/AI残量.app"
EXT="$APP/Contents/PlugIns/AIQuotaWidget.appex"
mkdir -p "$BUILD/ModuleCache" "$APP/Contents/MacOS" "$APP/Contents/Resources" "$EXT/Contents/MacOS"
printf 'ビルド領域: %s\n' "$BUILD"
export CLANG_MODULE_CACHE_PATH="$BUILD/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$BUILD/ModuleCache"
swift build --package-path "$ROOT" --scratch-path "$BUILD" --cache-path "$BUILD/Cache" -c release -j 2
BIN="$(swift build --package-path "$ROOT" --scratch-path "$BUILD" -c release --show-bin-path)"
cp "$BIN/AIQuota" "$APP/Contents/MacOS/AIQuota"
xcrun swiftc -O -parse-as-library -application-extension \
  -Xlinker -e -Xlinker _NSExtensionMain -Xlinker -u -Xlinker _main \
  -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$BUILD/ModuleCache" \
  -I "$BIN/Modules" -L "$BIN" -lQuotaCore \
  -framework SwiftUI -framework WidgetKit -framework Foundation \
  "$ROOT/Widget/QuotaWidget.swift" "$ROOT/Sources/QuotaApp/QuotaViews.swift" \
  -o "$EXT/Contents/MacOS/AIQuotaWidget"
ICONSET="$BUILD/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for px in 16 32 128 256 512; do
  sips -z $px $px "$ROOT/Resources/AppIcon.png" --out "$ICONSET/icon_${px}x${px}.png" >/dev/null
  sips -z $((px * 2)) $((px * 2)) "$ROOT/Resources/AppIcon.png" --out "$ICONSET/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
python3 "$ROOT/scripts/bundle.py" "$APP" "$EXT" "$BUILD"
codesign --force --sign - --entitlements "$ROOT/Widget/entitlements.plist" "$EXT"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
printf '作成しました: %s\n' "$APP"
