#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

version="${1:?usage: scripts/release.sh <version, e.g. 0.1.0>}"
identity="${SIME_RELEASE_IDENTITY:-Developer ID Application}"
profile="${SIME_NOTARY_PROFILE:-devsunb}"
tap="${SIME_TAP_DIR:-$(cd .. && pwd)/homebrew-tap}"
publish="${SIME_RELEASE_PUBLISH:-1}"
tag="v$version"
out=build/release
app="$out/DerivedData/Build/Products/Release/Sime.app"
zip="$out/Sime-$version.zip"
tapcask="$tap/Casks/sime.rb"

fail() { echo "release: $1" >&2; exit 1; }
render() { sed -e "s/@VERSION@/$1/" -e "s/@SHA256@/$2/" -e "s/@MACOS@/$3/"; }
tapped() { sed -n "$1" "$tapcask"; }
case "$version" in *[!0-9.]* | "" | .* | *.) fail "버전은 0.1.0처럼 숫자와 점으로 쓴다" ;; esac
if [ "$publish" = 1 ]; then
  [ -z "$(git status --porcelain)" ] || fail "커밋하지 않은 변경이 있다"
  git fetch -q origin
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "HEAD가 origin/main과 다르다"
  ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "태그 ${tag}가 이미 있다"
  [ -d "$tap/.git" ] || fail "tap 저장소가 없다: $tap (SIME_TAP_DIR로 정한다)"
  [ -z "$(git -C "$tap" status --porcelain)" ] || fail "tap 저장소에 커밋하지 않은 변경이 있다"
  git -C "$tap" fetch -q origin
  git -C "$tap" merge-base --is-ancestor origin/main HEAD || fail "tap 저장소가 origin/main보다 뒤처져 있다"
fi
if [ -f "$tapcask" ]; then
  prev="$(tapped 's/^  version "\(.*\)"$/\1/p')"
  git show "v$prev:scripts/cask.rb.in" \
    | render "$prev" "$(tapped 's/^  sha256 "\(.*\)"$/\1/p')" "$(tapped 's/^  depends_on macos: :\(.*\)$/\1/p')" \
    | cmp -s - "$tapcask" || fail "tap의 cask가 v${prev}의 scripts/cask.rb.in으로 만든 내용과 다르다. 고칠 내용은 템플릿에 옮긴다"
fi

./check
rm -rf "$out"
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release -derivedDataPath "$out/DerivedData" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" build

codesign --force --sign "$identity" --options runtime --timestamp --entitlements Sime/Sime.entitlements "$app"
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -q '^CodeDirectory .*flags=[^ ]*runtime' || fail "서명에 hardened runtime이 없다"
[ "$(lipo -archs "$app/Contents/MacOS/Sime")" = "x86_64 arm64" ] || fail "universal 빌드가 아니다"
[ "$(defaults read "$PWD/$app/Contents/Info" CFBundleShortVersionString)" = "$version" ] || fail "앱 버전이 ${version}이 아니다"
macos="$(brew ruby -e 'puts MacOSVersion.new(ARGV[0]).to_sym' "$(defaults read "$PWD/$app/Contents/Info" LSMinimumSystemVersion)")"

if [ "${SIME_RELEASE_NOTARIZE:-1}" = 1 ]; then
  ditto -c -k --keepParent "$app" "$zip"
  xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  rm "$zip"
fi
ditto -c -k --keepParent "$app" "$zip"
sha="$(shasum -a 256 "$zip" | cut -d ' ' -f 1)"
mkdir -p "$out/Casks"
render "$version" "$sha" "$macos" <scripts/cask.rb.in >"$out/Casks/sime.rb"
! grep -q '@[A-Z0-9]*@' "$out/Casks/sime.rb" || fail "scripts/cask.rb.in에 채우지 않은 자리가 남았다"
brew style "$out/Casks/sime.rb"
echo "release: $zip sha256=$sha"
[ "$publish" = 1 ] || { echo "release: 올리지 않고 멈춘다. 결과는 ${out}에 있다"; exit 0; }

git tag -s "$tag" -m "Sime $version"
git push origin "$tag"
gh release create "$tag" "$zip" --repo devsunb/sime --title "Sime $version" --generate-notes
mkdir -p "$tap/Casks"
cp "$out/Casks/sime.rb" "$tapcask"
git -C "$tap" add Casks/sime.rb
git -C "$tap" commit -m "sime $version"
git -C "$tap" push origin HEAD
