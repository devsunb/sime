#!/bin/sh
set -eu
cd "$(dirname "$0")"

./check

dd=build/DerivedData
app="$dd/Build/Products/Release/Sime.app"
rm -rf "$app"
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release -derivedDataPath "$dd" build

scripts/install.sh "$app"
