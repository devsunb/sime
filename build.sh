#!/bin/sh
set -eu
cd "$(dirname "$0")"

./check

dd=build/DerivedData
app="$dd/Build/Products/Release/Sime.app"
rm -rf "$app"
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release -derivedDataPath "$dd" \
  MARKETING_VERSION="$(git describe --tags --always --dirty | sed 's/^v//')" CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" build

scripts/install.sh "$app"
