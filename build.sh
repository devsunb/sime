#!/bin/sh
set -eu
cd "$(dirname "$0")"

./check

dd=build/DerivedData
app="$dd/Build/Products/Release/Sime.app"
rm -rf "$app"
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release -derivedDataPath "$dd" build

# 같은 인증서로 서명해 다시 빌드해도 손쉬운 사용 권한이 유지되게 한다
codesign --force --sign "Apple Development" --entitlements Sime/Sime.entitlements "$app"
codesign --verify --strict "$app"

installed="$HOME/Library/Input Methods/Sime.app"
pkill -x Sime || true
rm -rf "$installed"
mv "$app" "$installed"
