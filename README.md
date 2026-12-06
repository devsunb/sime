# Sime - 선비 입력기 (Seonbi Input Method Editor)

개인적으로 사용하기 위해 만든 macOS 용 한글 입력기

## 지원하는 한글 자판

- 두벌식 - 기본값
- 세모이 ([세벌식 모아치기 e](https://blog.naver.com/eekdland/220526834927))
- 영문 우선 (실험): 영문으로 바로 치고, 두벌식 한글로 읽히는 단어만 Space, Enter, Tab에서 한글로 바꾼다

## 설치

현재는 직접 빌드 후 설치하는 방법만 지원

Xcode가 설치되어 있어야 함

```bash
git clone https://github.com/devsunb/sime.git
cd sime

# 빌드
xcodebuild -project Sime.xcodeproj -scheme Sime -configuration Release build

# 테스트 실행
xcodebuild -project Sime.xcodeproj -scheme Sime -destination 'platform=macOS' test

# 설치
pkill -9 Sime.app
rm -rf ~/Library/Input\ Methods/Sime.app
mv ~/Library/Developer/Xcode/DerivedData/Sime-*/Build/Products/Release/Sime.app ~/Library/Input\ Methods/Sime.app
```

### 설정

설치 후 로그아웃/로그인 한 번 필요할 수 있음

시스템 설정 → 키보드 → 입력 소스 편집에서 한국어 - 선비 추가

### 권한

**손쉬운 사용** 권한 필요 (앱 시작 시 권한 요청)
- 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 Sime 앱 추가

필요한 이유:
- 특정 키 입력 시 한글 조합을 먼저 완료하기 위해 필요
  - Escape, 방향키, Home/End, Page Up/Down, F1-F12
  - Cmd/Ctrl/Opt 조합 키
- 손 뗄 때 입력(`processOnKeyUp`) 기능에도 필요하지만, 위 기능 때문에 항상 권한이 필요함

### 세모이 활성화 방법

터미널에서 아래 명령 실행

`defaults write dev.sunb.inputmethod.sime keyboard -int 1`
- `0`: 비활성화 (두벌식)
- `1`: 활성화 (세모이)

세부 설정은 아래 [설정](#설정) 섹션 참고

이렇게 한 이유: skhd, Hammerspoon 등을 이용해서 두벌식과 세모이를 쉽게 전환 가능

## 배경

컴퓨터를 좋아함
-> 오랜 시간 컴퓨터를 함 = 목, 허리, 손목 등 부상 우려

적은 움직임 = 빠른 속도 = 낮은 부하 -> 부상 위험 감소
-> 같은 글자를 더 적은 움직임으로, 더 빨리 치고 싶음
-> 스플릿 키보드, 입력기에 관심

한글 입력기 중에서는 세벌식 모아치기-e 자판에 관심이 생김
macOS를 사용하고 있어서 날개셋 입력기 사용이 불가능한 상태

구름 입력기나 Karabiner-Elements 기반으로 구현된 자판을 사용해보았는데
이어치기, 모아치기, 약어 중 일부가 원하는대로 동작하지 않았음

세벌식 다음 카페에서 숨통님이 macOS 용 세벌식 한글 입력기인 [팥알 입력기](https://github.com/soomtong/patim)를 만드셨다는 [게시물](https://cafe.daum.net/3bulsik/623N/324) 확인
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

### 영문 우선 모드 (실험)

```bash
defaults write dev.sunb.inputmethod.sime keyboard -int 2
```

키는 앱에 영문 그대로 들어간다. 그래서 터미널 명령, Vim normal mode, Espanso 트리거가 입력 소스와 상관없이 동작한다.
Space, Enter, Tab, 방향키, Home/End, Page Up/Down(Shift, Opt, Ctrl을 같이 눌러도)을 누르면 지난 공백 뒤에 친 단어를 판정하고, 한글이면 친 글자를 지우고 한글을 넣는다.

규칙은 하나다. 앱이나 줄 위치, 앞 단어는 보지 않는다.

> 낱자모 없이 한글로 읽히고 영어 목록에 없으면 한글, 나머지는 영문. 틀리면 Shift+Space.

- 글자 외의 문자(숫자, `/`, `_` 등)가 섞인 단어는 영문이다. 앞뒤 괄호와 문장부호는 떼고 본다.
- 표준 두벌식으로 조합했을 때 낱자모가 남으면 영문이다 (`ls` -> ㅣㄴ, `cd` -> ㅊㅇ, 한 글자는 모두 영문).
  - ㅋㅋ, ㅎㅎ, ㅇㅇ, ㄹㅇ, ㅜㅜ, ㅜ.ㅜ, ㅜㅡㅜ 같은 자모 표현과, 한글 단어에 붙인 ㅋㅋ, ㅠㅠ(좋다ㅋㅋ)는 한글이다.
  - 영어 뒤에 조사를 붙여 친 꼴은 조사만 바꾼다 (`githubdp` -> github에, `zfmf` -> z를).
- 완성 음절만 나와도 영어 목록에 있으면 영문이다 (`the`, `check`, `git`).
- 흔한 한국어나 자모 표현과 겹치는 단어는 바로 옆 단어로 정한다: 앞이나 뒤 단어가 한글이면 한글, 아니면 영문.
  - 대상: `rm`(그), `to`(새), `so`(내), `go`(해), `god`(행), `dir`(약), `cmd`(층), `cls`(친), `did`(양), `cp`(체), `du`(여), `gh`(호), `sh`(노), `dd`(ㅇㅇ), `cc`(ㅊㅊ), `fd`(ㄹㅇ)
  - 앞 단어가 한글이면 바로 바꾼다 (`dlrj go` -> 이거 해).
  - 아니면 영문으로 두고, 다음 단어가 한글로 확정될 때 함께 바꾼다 (`rm vkdlf` -> 그 파일, `rm -rf`는 그대로). 미리보기는 회색 한글을 보인다.
  - 옆에 한글이 없으면 영문이다. 그래서 ㅇㅇ, ㄹㅇ만 치고 Enter를 누르면 영문으로 남고, Shift+Space로 고른다.
  - `englishWords`나 `hangulWords`에 넣은 단어는 그 설정을 따른다.
- 키 코드와 글자가 다른 키 이벤트(Espanso가 넣는 글 등)를 받으면 치던 단어를 버린다. `;go` 같은 트리거는 `;`가 붙어 영문으로 남는다.
- Shift를 늦게 떼서 Shift 자리(QWERTOP) 바로 다음 글자가 대문자가 된 것은 소문자로 본다 (`TKfkd` -> 싸랑). 세 글자 이상 모두 대문자면 그대로 영문이다.
- Sime 두벌식의 순서 보정(모음 뒤 자음을 초성으로 넣기)은 판정에 쓰지 않고, 넣을 한글을 만들 때만 쓴다.

고치기: Shift+Space를 누를 때마다 다음 차례로 바꾼다. 차례는 영문, 영어+조사, 자모 묶음을 붙인 한글, 전체 한글이다 (`ask` -> a나 -> ㅁ나 -> ask).
- 확정한 바로 뒤에 누르면 방금 단어를 바꾼다.
- 단어를 치는 중에 누르면 판정 다음 차례로 확정한다.
- Shift로 친 글자 바로 뒤 0.35초 안의 Shift+Space는 그냥 Space로 본다.

미리보기: 치는 동안 커서 아래에 확정하면 보일 한글을 띄운다. 회색이면 영문으로 남고, Shift+Space로 그 한글을 고를 수 있다.

```bash
# 미리보기 끄기 (기본값 1)
defaults write dev.sunb.inputmethod.sime preview -int 0

# 늘 영문으로 둘 단어, 늘 한글로 바꿀 키열
defaults write dev.sunb.inputmethod.sime englishWords -array rm go
defaults write dev.sunb.inputmethod.sime hangulWords -array did
```

배열 설정은 다른 창으로 옮기거나 입력기를 다시 고를 때 다시 읽는다.

보안 입력(비밀번호 칸, 터미널의 Secure Keyboard Entry)이 켜져 있으면 키를 기록하지 않고 그대로 넘긴다.

알려진 한계:
- 보안 입력을 켜지 않는 터미널의 비밀번호 프롬프트(sudo 등)에서는 비밀번호가 한글로 읽히면 Enter에서 바뀌고 미리보기에도 보인다.
- 지우기는 Backspace 키 이벤트로 보내고, 그 뒤에 보낸 표시 키(F20)가 돌아오면 한글을 넣는다. 바꾸는 동안 친 키는 붙잡았다가 다시 보낸다. 표시 키가 제때 돌아오지 않으면 바꾸기를 멈추고 로그에 남긴다.
- Cmd+Enter는 앱 메뉴가 먼저 가져가 입력기에 오지 않으므로, 그 직전 단어는 바뀌지 않는다.
- 자동 완성이나 괄호 짝 넣기처럼 앱이 글을 더 넣으면 지울 글자 수가 어긋날 수 있다.
- Vim normal mode에서 한글로 읽히는 키 뒤에 Space를 누르면 지우기가 커서 이동으로 들어갈 수 있다. Esc를 누르면 친 단어를 버린다.
- `dubeolDouble`(연타 쌍자음) 설정의 시간 판정은 다시 조합할 때 반영되지 않는다.

영어 단어 목록(`Sime/EnglishFirst/EnglishWordList.swift`)은 `scripts/gen-english-words.py`로 만든다. 겹치는 단어를 어느 쪽에 둘지도 이 스크립트에 있다.
출처는 macOS `/usr/share/dict/words`(public domain), [NGSL](https://www.newgeneralservicelist.com/) 1.2(CC BY-SA 4.0),
[HaneulKeyboard](https://github.com/Hyunjin-Cho/HaneulKeyboard)의 `english_supplement`(Apache-2.0)다.
한국어 글은 한국어와 겹치는 영어 단어를 빼는 데만 쓰고 목록에 넣지 않는다.

```bash
python3 scripts/gen-english-words.py --haneul-dir <HaneulKeyboard>/Resources/IM --korean-corpus <한국어 글 폴더>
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

#### 로그 형식

```
[2025-01-01 12:00:00.000][INFO] [App] server activated
[2025-01-01 12:00:01.123][DEBUG] [Input] process 'r'
[2025-01-01 12:00:01.124][DEBUG] [Automata] preedit [r] [] []
```

카테고리: `[App]`, `[Config]`, `[Input]`, `[Automata]`, `[Timing]`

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
