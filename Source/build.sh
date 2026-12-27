#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/build}"
app="$out/满区鼠标.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
copy="$(mktemp -d)"
trap 'rm -rf "$copy"' EXIT
sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -sdk "$sdk" -target "${arch}-apple-macos14.0" ManquCursor.swift -o "$copy/$arch"
done
xcrun lipo -create "$copy/arm64" "$copy/x86_64" -output "$app/Contents/MacOS/ManquCursor"
cp Info.plist "$app/Contents/"
cp Resources/{favicon.png,pet.json,spritesheet.webp,atlas-fixed.png,crawl-right.png,crawl-left.png} "$app/Contents/Resources/"
mkdir -p "$copy/Manqu.iconset"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" Resources/favicon.png --out "$copy/Manqu.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z "$((s*2))" "$((s*2))" Resources/favicon.png --out "$copy/Manqu.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$copy/Manqu.iconset" -o "$app/Contents/Resources/Manqu.icns"
chmod 755 "$app/Contents/MacOS/ManquCursor"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/ManquCursor" --self-test
echo "$app"
