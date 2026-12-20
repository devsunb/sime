# Sime - 선비 입력기 (Seonbi Input Method Editor)

개인적으로 사용하기 위해 만든 macOS 용 한글 입력기

## 지원하는 한글 자판

- 두벌식 - 기본값
- 세모이 ([세벌식 모아치기 e](https://blog.naver.com/eekdland/220526834927))
- 한영 자동 (실험): 영문으로 바로 치고, 두벌식 한글로 읽히는 단어만 Space, Enter, Tab, 괄호에서 한글로 바꾼다

## 설치

직접 빌드해 설치하는 방법만 있음. Xcode와 `Apple Development` 서명 인증서(Xcode 설정의 Accounts에서 만듦)가 필요함.

### 1. 빌드와 설치

```bash
git clone https://github.com/devsunb/sime.git
cd sime
sh build.sh   # Release 빌드, 서명, ~/Library/Input Methods/Sime.app 에 설치
```

같은 인증서로 서명하므로 다시 빌드해도 손쉬운 사용 권한이 유지됨. 새 판으로 바꿀 때도 `sh build.sh`만 다시 실행함.

`build.sh`는 검사(`./check`)가 통과해야 빌드와 설치로 넘어가고, 어느 단계든 실패하면 설치된 Sime는 그대로 둠.

재부팅 뒤 ssh로 들어간 셸에서는 로그인 키체인을 쓰지 못해 서명이 `errSecInternalComponent`로 실패할 수 있음(macOS 27.2.1에서 확인). 그 Mac의 화면에서 연 터미널에서 실행함.

검사는 `./check`로 돌림. 주석, 테스트 대상의 소스 목록, 알림 이름을 정적으로 검사하고(`scripts/check_static.py`), 서명과 설치 단계(`scripts/install.sh`)를 임시 폴더에서 시험하고, 전체 테스트를 돌리고, 장면 페이지(`docs/auto-switch.html`)의 데이터가 지금 엔진과 같은지 봄. `./check --full`은 빈 DerivedData에서 빌드함.

### 2. 입력 소스 추가

시스템 설정 → 키보드 → 입력 소스 편집에서 한국어 - 선비를 추가함. 목록에 없으면 로그아웃 뒤 다시 로그인함.

### 3. 손쉬운 사용 권한

Sime가 시작할 때 요청함. 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 Sime를 켬.

필요한 이유:
- 특정 키 입력 시 한글 조합을 먼저 완료하기 위해 필요
  - Escape, 방향키, Home/End, Page Up/Down, F1-F12
  - Cmd/Ctrl/Opt 조합 키
- 손 뗄 때 입력(`processOnKeyUp`) 기능에도 필요하지만, 위 기능 때문에 항상 권한이 필요함

### 4. 자판 고르기

입력 메뉴에서 '한영 자동'이나 '두벌식'을 고르거나, 터미널에서 자판 번호를 씀(0: 두벌식, 1: 세모이, 2: 한영 자동).

```bash
defaults write dev.sunb.inputmethod.sime keyboard -int 2
```

skhd, Hammerspoon 등에서 이 명령으로 자판을 바꿀 수 있음. 세부 설정은 아래 [설정](#설정) 절에 있음.

### 5. ABC 빼기 (한영 자동만 쓸 때)

한영 자동 모드는 영문도 Sime가 치므로 ABC가 필요 없음. macOS 설정 화면은 마지막 자판 배열인 ABC를 지우지 못하게 해서, 켜진 입력 소스 목록에서 스크립트로 뺌.

Sime를 고르고 한영 자동 모드에서 영문이 들어가는 것을 본 뒤 실행함. Sime를 고른 상태가 아니면 스크립트가 멈춤.

```bash
sh scripts/remove-abc.sh   # 그다음 로그아웃
```

- 로그아웃하면 빠지고 재부팅 뒤에도 유지됨
- 한영 자동 모드는 보안 입력 중 키를 그대로 넘기므로 비밀번호 칸에서도 영문이 들어감
- 되돌릴 때는 설정 화면에서 ABC를 다시 추가함
- Sime에 영문 입력 모드(`ComponentInputModeDict`)를 두어 ABC를 대신하게 하는 방법은 macOS가 받아들이지 않았음

## 배경

컴퓨터를 좋아함
-> 오랜 시간 컴퓨터를 함 = 목, 허리, 손목 등 부상 우려

적은 움직임 = 빠른 속도 = 낮은 부하 -> 부상 위험 감소
-> 같은 글자를 더 적은 움직임으로, 더 빨리 치고 싶음
-> 스플릿 키보드, 입력기에 관심

한글 입력기 중에서는 세벌식 모아치기-e 자판에 관심이 생김
macOS를 사용하고 있어서 날개셋 입력기 사용이 불가능한 상태

구름 입력기나 Karabiner-Elements 기반으로 구현된 자판을 사용해보았는데
이어치기, 모아치기, 약어 중 일부가 원하는 대로 동작하지 않았음

세벌식 다음 카페에서 숨통 님이 macOS 용 세벌식 한글 입력기인 [팥알 입력기](https://github.com/soomtong/patim)를 만드셨다는 [게시물](https://cafe.daum.net/3bulsik/623N/324) 확인
팥알 입력기가 세모이 자판은 지원하지 않는 것 같아서 추가해보려고 시도하다 어려움 느낌
README를 읽다가 참고한 프로젝트로 나빌 입력기 for 맥이 링크되어 있어 코드를 읽어보니 여기서 출발하는 게 조금 더 쉬울 것 같다고 생각

## 기능

### 모아치기 종성 넘김

"서울"을 모아치기로 입력할 때, "서"를 입력한 상태에서 "울"의 종성인 "ㄹ"을 가장 먼저 입력하는 경우 "설우"가 될 수 있다.
이를 방지하기 위해서 다음과 같은 조건을 가지고 종성을 다음 글자로 넘기는 기능을 구현하였다.

- 현재 입력 중인 글자에 종성이 존재하고,
- 이번 입력된 낱자로 인해 다음 글자로 넘어가게 되는 시점에,
    - "서울" 예시에서는, "설"이 입력된 상태에서 "ㅇ" 이나 "ㅜ" 가 입력되는 시점이라고 보면 됨
- 직전 키와 입력 시간 간격이 임계치(기본적으로 150 ms) 미만인 경우
- 최근 연속 입력된 모든 종성을 다음 글자로 넘긴다.

### 약어

일단 IMKit 에서는 keyUp 이벤트를 기본적으로 처리하지 못하는 것으로 보인다.

- [cocoa - IMKit to catch NSKeyup event - Stack Overflow](https://stackoverflow.com/questions/23620864/imkit-to-catch-nskeyup-event)

그래서 기존과 같이 keyDown 시 입력을 처리하는 구조에서 약어 매칭을 진행하는 입력 대기열을 만들어서 약어를 구현했었다.
그리고 나니 keyDown 시 입력을 처리하면 약어 시퀀스를 포함하는 글자를 입력하는 게 어렵다는 것을 깨달았다.

예를 들어 `jw` 또는 `wj`를 입력하면 `입니다.`로 확장되어야 하는데, `jdw`를 입력하면 `입`이라는 글자가 입력되어야 한다.
근데 모아치기가 가능하니 `입`을 입력할 때는 `jdw`가 아니라 `jwd`나 `dwj`와 같이 입력해도 된다.
이때 `jwd`는 `입`이 아니라 `입니다.ㅣ`가 되어 버리고, `dwj`는 `ㅇ입니다.`가 되어 버리는 문제가 발생한다.

그래서 keyUp 시 입력 이벤트를 처리할 수 있도록 수정하였다.
keyUp 이벤트를 정상적으로 모니터 하려면 손쉬운 사용 권한을 허용해야 한다.

## 설정

터미널에서 `defaults` 명령어로 설정합니다. 변경 즉시 반영됩니다.

### 자판 선택

```bash
# 두벌식 (기본값)
defaults write dev.sunb.inputmethod.sime keyboard -int 0

# 세모이
defaults write dev.sunb.inputmethod.sime keyboard -int 1
```

### 한영 자동 모드 (실험)

```bash
defaults write dev.sunb.inputmethod.sime keyboard -int 2
```

영문으로 바로 치고, 단어가 끝날 때 두벌식 한글로 읽히는 단어만 한글로 바꿈. 한/영 전환 없이 쓰려고 만듦.

- 한글로 바뀔 단어면 치는 동안 커서 아래에 미리보기를 띄움
- Space, Enter, Tab, 방향키, 괄호(`(`, `)`)처럼 단어를 끝내는 키를 누르면 그 단어를 한글로 바꿈
- 바꾸기 키(기본 F19)로 바로 앞 단어를 고침
  - 영문으로 남은 단어: 한글 후보를 돈 뒤 친 그대로 (`ask` -> a나 -> ㅁ나 -> ask)
  - 한글로 바뀐 단어: 친 그대로, 그다음 나머지 후보
  - 고칠 단어가 없으면(Enter, 방향키, 클릭 뒤) 커서 바로 앞 단어: 한글은 친 키열로 돌려 오타를 고친 뒤 Space로 다시 한글로 바꿈 (`안녕하세오` -> dkssudgktpdh)
- 커서를 옮기거나 클릭해 단어가 끊긴 뒤 이어 치면, 바꾸기 키로 영문으로 돌린 단어의 끝이거나 이어 친 글자만으로는 깨질 때 앞 영문과 합쳐 판정함
- zsh, nvim, Emacs evil 같은 프로그램이 명령 키라고 알려 주면 그 단어는 자동으로 바꾸지 않음
  - zsh는 앱에 든 통합 파일(`Sime.app/Contents/Resources/sime.zsh`)을 읽으면 알림을 보냄. 명령이 도는 동안 2초 안에 미리 친 명령도 자동으로 바꾸지 않음
- Raycast처럼 첫 단어를 명령으로 받는 앱은 설정(`firstWordEnglishApps`)에 넣으면 입력 칸 맨 앞 단어를 영문으로 둠
  - 그 앱에서도 이름이 설정(`firstWordEnglishFields`)의 글로 시작하는 입력 칸만 영문으로 둠. 기본값은 Raycast 루트 검색 칸이라 클립보드 기록 같은 다른 칸의 첫 단어는 한글로 바꿈

판정 규칙, 알림을 거는 법, 알려진 한계는 [docs/auto-switch.org](docs/auto-switch.org)에 정리함. `docs/auto-switch.html`을 브라우저로 열면 장면마다 키를 하나씩 눌러 볼 수 있음.

```bash
defaults write dev.sunb.inputmethod.sime flipKey -int 80          # 바꾸기 키 코드 (기본 F19, 음수면 끔)
defaults write dev.sunb.inputmethod.sime shiftSpaceFlip -int 0    # Shift+Space 바꾸기 끄기 (기본 1)
defaults write dev.sunb.inputmethod.sime preview -int 0           # 미리보기 끄기 (기본 1)
defaults write dev.sunb.inputmethod.sime firstWordEnglishApps -array com.raycast.macos  # 첫 단어를 영문으로 둘 앱 (기본 없음)
defaults write dev.sunb.inputmethod.sime firstWordEnglishFields -array "Search for apps or commands"  # 그 앱에서 첫 단어를 영문으로 둘 입력 칸 이름의 앞부분 (기본 Raycast 루트 검색 칸, 빈 배열이면 모든 칸)
defaults write dev.sunb.inputmethod.sime inlineCompletionApps -array com.apple.campo  # 첫 Backspace가 자동 완성만 지우는 앱 (기본 앱 서랍)
```

입력 메뉴에서 '한영 자동'과 '두벌식'을 고를 수 있음. 타자 연습 사이트처럼 조합하며 쳐야 하는 곳에서는 두벌식으로 바꿈.

#### 사용자 단어

`~/.config/sime/english.txt`에 늘 영문으로 둘 단어를, `~/.config/sime/korean.txt`에 늘 한글로 바꿀 키열을 한 줄에 하나씩 씀. `#`으로 시작하는 줄과 빈 줄은 건너뛰고, 공백 뒤의 `#`부터 줄 끝까지는 주석으로 봄. 파일을 고치면 다음 단어 경계에서 다시 읽음.

```text
# ~/.config/sime/english.txt
corfu
vertico
```

`korean.txt`에서 `*`로 끝나는 줄은 그 앞부분을 한글로 보고, 뒤에 조사가 와도 영어+조사로 나누지 않음. `gown*` 한 줄이면 `gown`(해주), `gownaus`(해주면), `gownrh`(해주고)가 모두 한글이 됨.

```text
# ~/.config/sime/korean.txt
gown*  # 해주, 해주면, 해주고
```

영어+조사로 나뉜 단어를 바꾸기 키로 통째 한글로 고치고 그대로 다음 단어로 넘어가면, Sime가 그 키열을 `~/.config/sime/learned.txt`에 적고 다음부터 한글로 바꿈. 줄을 지우면 잊음. 고친 단어의 키열만 적고, 한글을 영문으로 되돌린 것은 배우지 않음(셸에서는 영어, 대화에서는 한글인 단어가 많음).

#### 영어 단어 목록

기본 영어 목록(`Sime/AutoSwitch/EnglishWordList.swift`)은 `scripts/gen-english-words.py`로 만든 생성물이라 직접 고치지 않음.
출처는 macOS `/usr/share/dict/words`(public domain), [NGSL](https://www.newgeneralservicelist.com/) 1.2(CC BY-SA 4.0),
[HaneulKeyboard](https://github.com/Hyunjin-Cho/HaneulKeyboard)의 `english_supplement`(Apache-2.0).
한국어 글은 한국어와 겹치는 영어 단어를 빼는 데만 쓰고 목록에 넣지 않음.
자기 셸의 alias와 함수 이름, 홈 아래 명령 폴더(`~/.local/bin`, mise shims)의 이름은 공개 목록에 넣지 않고 사용자 단어 파일(`english.txt`)에 넣음. 생성기는 `--zsh`나 `--command-dir`로 줄 때만 그 이름을 모음. 생성물 머리에 쓴 명령 폴더와 zsh 이름을 넣었는지를 적음.

```bash
python3 scripts/gen-english-words.py --haneul-dir <HaneulKeyboard>/Resources/IM --korean-corpus <한국어 글 폴더> [--command-dir <명령 폴더> ...]
```

### 손 뗄 때 입력 처리

세모이 약어 기능 사용하려면 활성화해야 함

```bash
# 비활성 (기본값)
defaults write dev.sunb.inputmethod.sime processOnKeyUp -int 0

# 활성
defaults write dev.sunb.inputmethod.sime processOnKeyUp -int 1
```

### 모아치기 입력 간격 임계치

모아치기 종성 넘김 및 동일 초/중/종성 연속 입력 시 글자 분리 기준 시간 (밀리초)
- 종성이 있는 글자에서 다음 글자로 넘어가는 시점에 (fallbackProc 호출 시)
- 입력 간격이 임계치 이내면 종성을 다음 글자로 넘김

예시 ("서울" 입력):
1. "서" 입력 완료
2. "울"을 모아치기로 빠르게 입력 → "ㄹ"이 먼저 들어가면 "설"이 됨
3. "ㅇ" 또는 "ㅜ" 입력 시 fallback 발생
4. 입력 간격이 150ms 이내면 → "ㄹ"을 종성에서 제거 → "서" + "울"

```bash
# 기본값: 150ms
defaults write dev.sunb.inputmethod.sime inputDeltaThreshold -int 150
```

### 두벌식 연타로 쌍자음

0이면 비활성화 (Shift 사용), 양수면 활성화 + 연타 인식 임계치 (밀리초)

자음이 설정된 시간 내에 연속 입력 시 쌍자음으로 합쳐짐

```bash
# Shift 사용 (기본값)
defaults write dev.sunb.inputmethod.sime dubeolDouble -int 0

# 연타 활성화 (200ms 임계치)
defaults write dev.sunb.inputmethod.sime dubeolDouble -int 200
```

### 두벌식 순서 보정

0이면 표준 두벌식(기본값), 1이면 두 가지를 보정함. 한영 자동의 판정은 이 설정과 `dubeolDouble`을 따르지 않음

- 모음만 친 글자 뒤의 자음을 그 글자의 초성으로 받음 (ㅜ, ㅋ -> 쿠)
- 같은 모음을 연타하면 합침 (ㅐㅐ -> ㅒ, ㅔㅔ -> ㅖ)

```bash
# 표준 두벌식 (기본값)
defaults write dev.sunb.inputmethod.sime dubeolReorder -int 0

# 순서 보정
defaults write dev.sunb.inputmethod.sime dubeolReorder -int 1
```

### 디버그 로그

```bash
# 활성화 (~/Library/Logs/Sime.log에 기록)
defaults write dev.sunb.inputmethod.sime debug -bool true

# 비활성화
defaults write dev.sunb.inputmethod.sime debug -bool false

# 로그 실시간 확인
tail -f ~/Library/Logs/Sime.log
```

#### 로그 레벨

| 레벨 | 설명 | 항상 기록 |
|------|------|----------|
| ERROR | 예상치 못한 오류 | O |
| INFO | 설정 변경, 앱 시작/종료 | O |
| DEBUG | 키 입력, 조합 상태 등 상세 정보 | X (debug 활성화 시만) |

한영 자동 모드는 자동으로 바꿀 때 `[Stats] auto`, 바꾸기 키나 Shift+Space로 바꿀 때 `[Stats] flip`, 바꿀 것이 없을 때 `[Stats] flip-none`을 INFO로 남긴다. 앱 글에 없다고 보고 친 키를 버리면 `[Stats] trim`, 바꾸기 키가 앞 단어를 앱 글에서 찾지 못하면 `[Stats] flip-missing`, 바꾸기 키로 고친 단어를 `learned.txt`에 적으면 `[Stats] learn`을 남긴다. 친 글은 남기지 않는다. 날짜별로 세려면 `rg -o "^\[[0-9-]+ .*\[Stats\] [a-z-]+" ~/Library/Logs/Sime.log | awk '{print substr($1,2), $NF}' | sort | uniq -c`를 쓴다.

DEBUG는 친 글자를 그대로 남긴다(`[Automata] preedit`). 진단이 끝나면 끄고, 남기면 안 되는 것을 쳤으면 로그에서 지운다.

#### 로그 형식

```
[2025-01-01 12:00:00.000][INFO] [App] server activated
[2025-01-01 12:00:01.123][DEBUG] [Input] process 'r'
[2025-01-01 12:00:01.124][DEBUG] [Automata] preedit [r] [] []
```


### 현재 설정 확인

```bash
defaults read dev.sunb.inputmethod.sime
```

### 설정 초기화

```bash
defaults delete dev.sunb.inputmethod.sime
```

## 문제 해결

### 로그 확인

```bash
tail -f ~/Library/Logs/Sime.log
```

## 참고한 프로젝트

- [나빌 입력기 for 맥](https://github.com/navilera/NavilIMEforMac): 한글 오토마타 코드 GPL-3.0
- [soomtong/patim](https://github.com/soomtong/patim)
- [rime/squirrel](https://github.com/rime/squirrel)
