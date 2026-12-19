#!/bin/sh
# macOS 설정 화면은 마지막 자판 배열인 ABC를 지우지 못하게 해서 목록을 직접 고친다.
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
  if ! { defaults read "$domain" "$key"; defaults read com.apple.inputsources AppleEnabledThirdPartyInputSources; } 2>/dev/null |
    grep -q dev.sunb.inputmethod.sime; then
    echo "remove-abc: 켜진 입력 소스 목록에 Sime가 없음. 시스템 설정의 입력 소스에서 한국어 - 선비를 추가한 뒤 다시 실행" >&2
    exit 1
  fi
  f=$(mktemp -t HIToolbox)
  defaults export "$domain" "$f"
  cp "$f" "$f.bak"
fi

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
