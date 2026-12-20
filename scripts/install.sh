#!/bin/sh
set -eu
app="$1"
identity="${SIME_SIGN_IDENTITY:-Apple Development}"
dir="${SIME_INSTALL_DIR:-$HOME/Library/Input Methods}"
entitlements="$(dirname "$0")/../Sime/Sime.entitlements"

# 같은 인증서로 서명해 다시 빌드해도 손쉬운 사용 권한이 유지되게 한다
codesign --force --sign "$identity" --options runtime --entitlements "$entitlements" "$app"
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -q '^CodeDirectory .*flags=[^ ]*runtime' || { echo "install: 서명에 hardened runtime이 없어 설치하지 않는다" >&2; exit 1; }

installed="$dir/Sime.app"
pkill -x Sime || true
rm -rf "$installed"
mv "$app" "$installed"
