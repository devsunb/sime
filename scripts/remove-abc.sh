#!/bin/sh
# 켜진 입력 소스 목록(AppleEnabledInputSources)에서 ABC 자판을 뺀다. 로그아웃하면 적용된다.
# macOS 설정 화면은 마지막 자판 배열인 ABC를 지우지 못하게 해서 목록을 직접 고친다.
# 한영 자동 모드는 영문도 Sime가 치므로 ABC 없이 쓸 수 있다. 되돌릴 때는 설정 화면에서 ABC를 다시 추가한다.
#
# 사용법: sh scripts/remove-abc.sh [plist 파일]
#   파일을 주면 그 파일만 고치고 설정에 넣지 않는다(시험용).
set -eu

domain=com.apple.HIToolbox
key=AppleEnabledInputSources
pb=/usr/libexec/PlistBuddy

if [ $# -gt 0 ]; then
  f=$1
else
  # ABC를 빼면 남는 자판이 Sime뿐이라, Sime를 쓰고 있을 때만 뺀다
  if ! defaults read "$domain" AppleSelectedInputSources 2>/dev/null | grep -q dev.sunb.inputmethod.sime; then
    echo "remove-abc: 지금 고른 입력 소스가 Sime가 아님. Sime를 고르고 영문이 들어가는지 본 뒤 다시 실행" >&2
    exit 1
  fi
  f=$(mktemp -t HIToolbox)
  defaults export "$domain" "$f"
  cp "$f" "$f.bak"
fi

# 뒤에서부터 지워야 앞 항목의 번호가 바뀌지 않는다
n=0
while "$pb" -c "Print :$key:$n" "$f" >/dev/null 2>&1; do n=$((n + 1)); done
removed=0
i=$((n - 1))
while [ "$i" -ge 0 ]; do
  name=$("$pb" -c "Print :$key:$i:KeyboardLayout\\ Name" "$f" 2>/dev/null || true)
  if [ "$name" = ABC ]; then
    "$pb" -c "Delete :$key:$i" "$f"
    removed=$((removed + 1))
  fi
  i=$((i - 1))
done

if [ "$removed" -eq 0 ]; then
  [ $# -gt 0 ] || rm -f "$f" "$f.bak"
  echo "remove-abc: 켜진 목록에 ABC가 없음"
  exit 0
fi
if [ $# -eq 0 ]; then
  defaults import "$domain" "$f"
  echo "remove-abc: ABC를 뺐음. 로그아웃하면 적용됨(전 설정: $f.bak)"
else
  echo "remove-abc: $f 에서 ABC를 뺐음"
fi
