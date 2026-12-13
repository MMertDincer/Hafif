#!/bin/bash
# Hafif'i derler ve dist/Hafif.app paketini oluşturur.
#   ./build.sh          -> sadece bu Mac'in işlemcisi için (hızlı)
#   ./build.sh release  -> Apple Silicon + Intel (paylaşmak için) ve dist/Hafif.zip
set -euo pipefail
cd "$(dirname "$0")"

APP=dist/Hafif.app
if [[ "${1:-}" == "release" ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN=.build/apple/Products/Release/Hafif
else
  swift build -c release
  BIN=.build/release/Hafif
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Hafif"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

codesign --force --deep -s - "$APP"
echo "Hazır: $APP"

if [[ "${1:-}" == "release" ]]; then
  rm -f dist/Hafif.zip
  ditto -c -k --keepParent "$APP" dist/Hafif.zip
  cp Resources/KURULUM.txt dist/ 2>/dev/null || true
  echo "Paylaşım dosyası: dist/Hafif.zip"
fi
