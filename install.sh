#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
SOURCE="$ROOT/AI残量.app"
DEST="/Applications/AI残量.app"
if [[ ! -d "$SOURCE" ]]; then
  printf '先に bash build.sh を実行してください。\n' >&2
  exit 1
fi
if [[ -d "$DEST" ]]; then
  EXISTING_ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$DEST/Contents/Info.plist")"
  if [[ "$EXISTING_ID" != 'local.ayato.AIQuotaWidget' ]]; then
    printf '同名の別アプリがあるため中止しました。\n' >&2
    exit 1
  fi
fi
codesign --verify --deep --strict "$SOURCE"
ditto "$SOURCE" "$DEST"
codesign --verify --deep --strict "$DEST"
LSREGISTER='/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
"$LSREGISTER" -u "$SOURCE"
"$LSREGISTER" -f "$DEST"
printf 'インストールしました: %s\n' "$DEST"
