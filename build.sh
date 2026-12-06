rm -rf ~/Library/Developer/Xcode/DerivedData/Sime-*/Build/Products/Release/Sime.app
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release build

# 같은 인증서로 서명해 다시 빌드해도 손쉬운 사용 권한이 유지되게 한다
codesign --force --sign "Apple Development" --entitlements Sime/Sime.entitlements \
  ~/Library/Developer/Xcode/DerivedData/Sime-*/Build/Products/Release/Sime.app

# [install]
pkill Sime
rm -rf ~/Library/Input\ Methods/Sime.app
mv ~/Library/Developer/Xcode/DerivedData/Sime-*/Build/Products/Release/Sime.app ~/Library/Input\ Methods/Sime.app
