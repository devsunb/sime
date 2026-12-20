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
staged="$dir/.Sime.app.new"
backup="$dir/.Sime.app.old"
rollback() {
  rm -rf "$staged"
  if [ -e "$backup" ]; then
    { rm -rf "$installed" && mv "$backup" "$installed"; } || { echo "install: $1. 설치본을 되돌리지 못했다. 백업: $backup" >&2; exit 1; }
  fi
  echo "install: $1. 설치본은 그대로 두었다" >&2
  exit 1
}

rm -rf "$staged" "$backup"
mv "$app" "$staged" || rollback "새 판을 설치 폴더로 옮기지 못했다"
if [ -e "$installed" ]; then
  mv "$installed" "$backup" || rollback "설치본을 백업하지 못했다"
fi
mv "$staged" "$installed" || rollback "새 판을 설치하지 못했다"
pkill -x Sime || [ $? -eq 1 ] || rollback "Sime를 다시 띄우지 못했다"
rm -rf "$backup"
