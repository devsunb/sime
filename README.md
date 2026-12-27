# Sime - 선비 입력기 (Seonbi Input Method Editor)

개인적으로 쓰려고 만든 macOS용 한글 입력기다. 지원하는 자판은 다음과 같다.

| 번호 | 자판             | 설명                                                                                                                                              |
|------|------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| 0    | 두벌식           | 기본값. 표준 두벌식이고, 순서 보정과 연타 쌍자음을 설정으로 켤 수 있다                                                                            |
| 1    | 세모이           | [세벌식 모아치기 e](https://blog.naver.com/eekdland/220526834927). 모아치기 종성 넘김과 약어(키 두세 개를 함께 눌러 자주 쓰는 말 치기)를 지원한다 |
| 2    | 한영 자동 (실험) | 영문으로 바로 치고, 두벌식 한글로 읽히는 단어만 단어가 끝날 때 한글로 바꾼다                                                                      |

## 설치

### 1. Homebrew로 설치

```bash
brew install --cask devsunb/tap/sime
```

macOS 15 이상이 필요하다.

새 판은 `brew upgrade --cask sime`으로 받는다. 같은 인증서로 서명하므로 손쉬운 사용 권한은 그대로 남는다. 설치하거나 업그레이드하면 실행 중인 Sime를 끝내고, 다음에 입력 소스를 쓸 때 새 판이 뜬다. 직접 빌드해 설치한 Sime가 이미 있으면 brew가 덮어쓰지 않으므로 `--force`를 붙인다. 이때 서명 인증서가 바뀌므로 [손쉬운 사용 권한](#3-손쉬운-사용-권한)을 다시 켠다.

직접 빌드해 설치하는 방법은 [개발](#개발) 절에 있다.

### 2. 입력 소스 추가

시스템 설정 > 키보드 > 입력 소스 편집에서 한국어 - 선비를 추가한다. 목록에 없으면 로그아웃했다가 다시 로그인한다.

### 3. 손쉬운 사용 권한

Sime가 시작할 때 권한을 요청한다. 시스템 설정 > 개인정보 보호 및 보안 > 시스템 및 앱 보호 기능 오버라이드에서 Sime를 추가한다.

Sime는 다음 키를 앱보다 먼저 보고 조합 중인 한글을 끝내야 해서 이 권한이 필요하다.

- Escape, 방향키, Home/End, Page Up/Down, F1-F12
- Cmd, Ctrl, Opt 조합 키

세모이 약어에 쓰는 손 뗄 때 입력 처리(`processOnKeyUp`)에도 이 권한이 필요하다.

한영 자동이 한글로 고쳐 쓸 때 보내는 Backspace에도 이 권한이 필요하다. 권한이 없으면 단어를 친 그대로 두고, 커서 아래에 "손쉬운 사용 권한이 없어 영문으로 둡니다"를 띄운다.

### 4. 자판 고르기

입력 메뉴에는 '한영 자동'과 '두벌식'만 있다. 세모이를 포함한 모든 자판은 터미널에서 위 표의 번호로 고를 수 있다. skhd, Hammerspoon에서 이 명령을 불러 자판을 바꿀 수도 있다.

```bash
defaults write dev.sunb.inputmethod.sime keyboard -int 2
```

### 5. ABC 빼기 (한영 자동만 쓸 때)

한영 자동 모드는 영문도 Sime가 치므로 ABC 입력 소스가 필요 없다. macOS 설정 화면은 ABC를 지우지 못하게 하므로, 스크립트로 켜진 입력 소스 목록에서 뺀다.

Sime를 고르고 한영 자동 모드에서 영문이 들어가는 것을 확인한 뒤 실행한다. Sime를 고른 상태가 아니면 스크립트가 멈춘다.

```bash
sh scripts/remove-abc.sh   # 그다음 로그아웃
```

- 로그아웃하면 ABC가 빠지고, 재부팅 뒤에도 빠진 채로 유지된다.
- 한영 자동 모드는 보안 입력 중에는 키를 그대로 넘기므로, 비밀번호 칸에서도 영문이 들어간다. 비밀번호 칸이 아닌데 보안 입력이 켜져 있어 한글로 바뀌지 않으면 커서 아래에 안내를 띄운다. 비밀번호 칸이 있던 앱을 다시 켜면 대개 풀린다.
- 되돌릴 때는 설정 화면에서 ABC를 다시 추가한다.

## 설정

모든 설정은 터미널의 `defaults` 명령으로 바꾸고, 바꾸면 바로 반영된다. 첫 단어를 영문으로 두는 설정(`firstWordEnglishApps`, `firstWordEnglishFields`)만 다른 입력 칸이나 앱으로 옮겨 Sime가 다시 켜질 때 반영된다.

```bash
defaults read dev.sunb.inputmethod.sime     # 지금 설정 보기
defaults delete dev.sunb.inputmethod.sime   # 모든 설정을 기본값으로 되돌리기
```

## 한영 자동 모드 (실험)

한/영 전환 없이 쓰려고 만든 모드다. 영문으로 바로 치고, 단어가 끝날 때 두벌식 한글로 읽히는 단어만 한글로 바꾼다. 바꿀 때는 친 영문을 Backspace로 지우고 한글을 넣는다. 이 문서의 키열은 한글을 치려고 누른 영문 키 순서다(안녕 -> dkssud).

- 한글로 바뀔 단어면 치는 동안 커서 아래에 미리보기를 띄운다.
- Space, Enter, Tab, 방향키, 괄호(`(`, `)`)처럼 단어를 끝내는 키를 누르면 그 단어를 한글로 바꾼다.
- 영어 단어 뒤에 붙여 친 조사는 조사만 바꾼다(githubdp -> github에).
- 커서를 옮기거나 클릭해 단어가 끊긴 뒤 이어 친 글자는 보통 따로 판정한다. 다만 이어 친 글자만으로는 한글이 깨지거나, 앞 단어가 바꾸기 키로 영문으로 돌린 단어이면 앞 영문과 합쳐 판정한다.
- 타자 연습 사이트처럼 조합하며 쳐야 하는 곳에서는 입력 메뉴에서 '두벌식'으로 바꾼다.

판정 규칙, 셸과 편집기가 명령 입력 중임을 Sime에 알리게 하는 법, 알려진 한계는 [docs/auto-switch.org](docs/auto-switch.org)에 있다. `docs/auto-switch.html`을 브라우저로 열면 장면마다 키를 하나씩 눌러 볼 수 있다.

### 바꾸기 키

바꾸기 키(기본 F19)나 Shift+Space를 누르면 바로 앞 단어를 고친다. 키보드에 F19가 없으면 Karabiner-Elements 같은 리매핑 도구로 다른 키를 F19로 보내거나, 설정(`flipKey`)에 다른 키의 macOS 가상 키 코드를 넣는다(F19는 80). F17과 F20은 Sime가 내부에서 써서 고를 수 없다.

- 영문으로 남은 단어는 한글 후보를 차례로 돈 뒤 친 그대로 돌아온다(`ask` -> a나 -> ㅁ나 -> ask).
- 한글로 바뀐 단어는 먼저 친 그대로 돌아가고, 그다음 나머지 후보를 돈다.
- Enter, 방향키, 클릭 뒤처럼 고칠 단어가 없으면 커서 바로 앞 단어를 고친다. 한글이면 친 키열로 돌려 오타를 고칠 수 있게 하고, Space를 누르면 다시 한글로 바꾼다(`안녕하세오` -> dkssudgktpdh).

### 명령을 영문으로 두기

다음 경우에는 단어를 자동으로 바꾸지 않는다.

- zsh, nvim, Emacs evil 같은 프로그램이 명령 키를 받는 중이라고 알려 준 단어다. zsh는 `~/.zshrc`에서 앱에 든 통합 파일을 읽으면 알림을 보낸다. nvim과 Emacs에서 알리는 법은 [docs/auto-switch.org](docs/auto-switch.org)에 있다.

  ```zsh
  sime_zsh="$HOME/Library/Input Methods/Sime.app/Contents/Resources/sime.zsh"
  [[ -r $sime_zsh ]] && source $sime_zsh
  unset sime_zsh
  ```

- 셸에서 앞 명령이 도는 동안 미리 친 명령이다. zsh가 명령을 시작할 때 알림을 보내면, 그 뒤 2초 안에 같은 앱에서 치기 시작한 단어를 영문으로 둔다.
- Raycast처럼 첫 단어를 명령으로 받는 앱에서 입력 칸 맨 앞에 친 단어다. 앱은 설정(`firstWordEnglishApps`)에 bundle ID로 넣는다. 그 앱 안에서도 입력 칸의 이름이 설정(`firstWordEnglishFields`)의 글로 시작하는 칸만 해당한다. 입력 칸의 이름은 손쉬운 사용 정보의 제목, 설명, 플레이스홀더 가운데 하나다. 기본값은 Raycast 루트 검색 칸이라, 클립보드 기록 같은 다른 칸의 첫 단어는 한글로 바꾼다.

### 한영 자동 설정

```bash
defaults write dev.sunb.inputmethod.sime flipKey -int 80          # 바꾸기 키 코드 (기본 F19, 음수면 끔)
defaults write dev.sunb.inputmethod.sime shiftSpaceFlip -int 0    # Shift+Space 바꾸기 끄기 (기본 1)
defaults write dev.sunb.inputmethod.sime preview -int 0           # 미리보기 끄기 (기본 1)
defaults write dev.sunb.inputmethod.sime firstWordEnglishApps -array com.raycast.macos  # 첫 단어를 영문으로 둘 앱 (기본 없음)
defaults write dev.sunb.inputmethod.sime firstWordEnglishFields -array "Search for apps or commands"  # 그 앱에서 첫 단어를 영문으로 둘 입력 칸 이름의 앞부분 (기본 Raycast 루트 검색 칸, 빈 배열이면 모든 칸)
defaults write dev.sunb.inputmethod.sime inlineCompletionApps -array com.apple.campo  # 첫 Backspace가 자동 완성만 지우는 앱의 bundle ID (기본 앱 서랍 com.apple.campo와 Firefox)
defaults write dev.sunb.inputmethod.sime lateInsertApps -array com.mitchellh.ghostty  # 표시 키를 다 처리한 뒤에 한글을 넣을 앱의 bundle ID (기본 Ghostty)
```

### 사용자 단어

다음 파일에 한 줄에 하나씩 쓴다. `#`으로 시작하는 줄과 빈 줄은 건너뛰고, 공백 뒤의 `#`부터 줄 끝까지는 주석으로 본다. 파일을 고치면 다음 단어 경계에서 다시 읽는다.

- `~/.config/sime/english.txt`: 늘 영문으로 둘 단어
- `~/.config/sime/korean.txt`: 늘 한글로 바꿀 키열

```text
# ~/.config/sime/english.txt
corfu
vertico
```

`korean.txt`에서 `*`로 끝나는 줄은 그 앞부분을 한글로 보고, 뒤에 조사가 와도 영어+조사로 나누지 않는다. `gown*` 한 줄이면 `gown`(해주), `gownaus`(해주면), `gownrh`(해주고)가 모두 한글이 된다.

```text
# ~/.config/sime/korean.txt
gown*  # 해주, 해주면, 해주고
```

Sime는 바꾸기 키나 Shift+Space로 같은 결과로 연달아 두 번 고친 단어를 배운다. 배운 결과는 `~/.config/sime/learned.txt`에 적고, 다음부터 그 결과로 바꾼다. 배운 결과를 한 번 고치면 잊고 기본 판정으로 돌아간다. `english.txt`나 `korean.txt`로 정한 단어는 배우지 않는다.

```text
# ~/.config/sime/learned.txt
gownaus 해주면
gptcmt gptcmt
```

- 고친 뒤 다음 글자, Space, Enter, Tab, 이동 키로 넘어갈 때 마지막 결과를 본다. 여러 번 눌러 처음 결과로 돌아왔으면 고친 것으로 보지 않는다.
- 한 번 고친 단어를 다음에 고치지 않고 넘어가면 처음부터 다시 센다. `rm`(그)처럼 가끔만 영문으로 쓰는 단어가 예외 한 번에 뒤집히지 않게 한다.
- 한 번 고친 단어는 메모리에만 두어 Sime가 다시 뜨면 사라진다.
- 넘어간 뒤 돌아와 고치면, 넘어갈 때 센 것을 취소하고 고친 것으로 센다.
- 영문과 한글뿐 아니라 일부만 바꾼 결과(`gown면`, `gks/영`)도 배운다.
- 키열이 똑같을 때만 쓴다. `gownaus`(해주면)를 배워도 `gownrh`(해주고)는 그대로이므로, 이런 단어는 `korean.txt`에 `gown*`처럼 적는다.
- 다음은 세지 않는다.
  - 고친 뒤 Backspace를 누르거나, 앞서 친 단어의 오타를 고치려고 영문으로 돌렸을 때
  - zsh, nvim, Emacs의 알림이나 첫 단어 설정으로 영문으로 둔 단어
- 줄을 지우면 잊는다. 배운 단어는 친 그대로 파일에 남으므로, 남기면 안 되는 단어를 배웠으면 그 줄을 지운다.

### 영어 단어 목록

기본 영어 목록(`Sime/AutoSwitch/EnglishWordList.swift`)은 생성 스크립트(`scripts/gen-english-words.py`)가 만든 파일이라 직접 고치지 않는다. 출처는 다음과 같다.

- macOS `/usr/share/dict/words` (public domain)
- [NGSL](https://www.newgeneralservicelist.com/) 1.2 (CC BY-SA 4.0)
- [HaneulKeyboard](https://github.com/Hyunjin-Cho/HaneulKeyboard)의 `english_supplement` (Apache-2.0)

생성기에 주는 한국어 글 폴더(`--korean-corpus`)는 한글 키열과 겹치는 영어 단어를 빼는 데만 쓰고, 그 글을 목록에 넣지 않는다. 자기 셸의 alias와 함수 이름, 홈 아래 명령 폴더(`~/.local/bin`, mise가 만드는 shims 폴더)의 이름은 공개 목록에 넣지 않고 사용자 단어 파일(`english.txt`)에 넣는다. 생성기는 `--zsh`나 `--command-dir` 옵션을 줄 때만 그 이름을 모으고, 그 이름을 넣었는지를 생성물 머리에 적는다.

```bash
python3 scripts/gen-english-words.py --haneul-dir <HaneulKeyboard>/Resources/IM --korean-corpus <한국어 글 폴더> [--command-dir <명령 폴더> ...]
```

## 세모이

### 모아치기 종성 넘김

"서울"을 모아치기로 칠 때 "서" 다음에 "울"의 종성 "ㄹ"을 가장 먼저 누르면 "설우"가 될 수 있다. 그래서 다음 조건을 모두 만족하면 최근 연속으로 친 종성을 모두 다음 글자로 넘긴다.

- 지금 조합 중인 글자에 종성이 있다.
- 이번에 친 낱자 때문에 다음 글자로 넘어간다. "서울"에서는 "설"이 된 상태에서 "ㅇ"이나 "ㅜ"를 친 때다.
- 직전 키와의 간격이 임계치(기본 150ms)보다 짧다.

```bash
defaults write dev.sunb.inputmethod.sime inputDeltaThreshold -int 150   # 임계치 (밀리초, 기본 150)
```

### 약어와 손 뗄 때 입력 처리

세모이의 약어를 쓰려면 손 뗄 때 입력 처리(`processOnKeyUp`)를 켠다.

```bash
defaults write dev.sunb.inputmethod.sime processOnKeyUp -int 1   # 켜기 (기본 0)
```

키를 누를 때(keyDown) 입력을 처리하면 약어 키열을 포함하는 글자를 치기 어렵다. 예를 들어 `jw`나 `wj`는 `입니다.`로 펼쳐져야 하고 `jdw`는 `입`이 되어야 하는데, 모아치기에서는 `입`을 `jwd`나 `dwj`로도 칠 수 있다. keyDown에서 처리하면 `jwd`가 `입니다.ㅣ`, `dwj`가 `ㅇ입니다.`가 된다.

macOS 입력기 프레임워크(IMKit)는 키를 뗀 이벤트(keyUp)를 입력기에 넘기지 않는 것으로 보여([Stack Overflow](https://stackoverflow.com/questions/23620864/imkit-to-catch-nskeyup-event)), Sime는 손쉬운 사용 권한으로 keyUp 이벤트를 직접 받아 손을 뗄 때 입력을 처리한다.

## 두벌식

### 연타로 쌍자음

0이면 Shift로 쌍자음을 친다. 양수로 두면 그 시간(밀리초) 안에 같은 자음을 두 번 칠 때 쌍자음으로 합친다.

```bash
defaults write dev.sunb.inputmethod.sime dubeolDouble -int 200   # 200ms 안의 연타를 쌍자음으로 (기본 0)
```

### 순서 보정

0이면 표준 두벌식이고, 1이면 다음 두 가지를 보정한다. 한영 자동 모드의 판정은 이 설정과 `dubeolDouble`을 따르지 않는다.

- 모음만 친 글자 뒤의 자음을 그 글자의 초성으로 받는다(ㅜㅋ -> 쿠).
- 같은 모음을 연타하면 합친다(ㅐㅐ -> ㅒ, ㅔㅔ -> ㅖ).

```bash
defaults write dev.sunb.inputmethod.sime dubeolReorder -int 1   # 순서 보정 켜기 (기본 0)
```

## 로그와 문제 해결

로그는 `~/Library/Logs/Sime.log`에 쌓인다. ERROR(예상하지 못한 오류)와 INFO(설정 변경, Sime 시작과 종료, 한영 자동 모드의 동작)는 늘 남고, DEBUG(키 입력, 조합 상태)는 디버그 로그를 켰을 때만 남는다. INFO에는 친 글이 남지 않지만, 시각과 글자 수, 쓰던 앱의 bundle ID가 남는 줄이 있다. 로그는 이 맥에만 있고 Sime가 밖으로 보내지 않는다.

```bash
defaults write dev.sunb.inputmethod.sime debug -bool true    # 디버그 로그 켜기
defaults write dev.sunb.inputmethod.sime debug -bool false   # 끄기
tail -f ~/Library/Logs/Sime.log         # 실시간으로 보기
```

DEBUG는 친 글자(`[Automata] preedit`)와 입력 칸의 커서 앞에 있던 글을 그대로 남긴다. 진단이 끝나면 끄고, 남기면 안 되는 것을 쳤으면 로그에서 지운다.

```text
[2026-01-01 12:00:00.000] [INFO] [Config] debug=true
[2026-01-01 12:00:01.000] [DEBUG] [AutoSwitch] activate client=com.raycast.macos firstWord=true
[2026-01-01 12:00:02.000] [DEBUG] [Automata] preedit [d] [] []
```

한영 자동 모드는 친 글 없이 다음 이름을 INFO로 남겨, 얼마나 자주 바꾸고 고치는지 셀 수 있게 한다.

- `[Stats] auto`: 자동으로 바꿨다.
- `[Stats] flip`: 바꾸기 키나 Shift+Space로 바꿨다.
- `[Stats] flip-none`: 바꾸기 키를 눌렀지만 바꿀 것이 없었다.
- `[Stats] flip-missing`: 바꾸기 키가 앞 단어를 입력 칸의 글에서 찾지 못했다.
- `[Stats] trim`: 친 키가 입력 칸의 글에 없다고 보고 버렸다.
- `[Stats] keep reason=<이유>`: 단어를 영문으로 두었다. 이유는 `english`(영문으로 판정), `notification`(두기 알림), `typeahead`(미리 친 명령), `first-word`(명령 앱의 첫 단어), `inside-edit`(고치던 단어의 가운데)이다.

치던 단어에 두기 알림이 오거나 판정하기 전에 단어를 버리면 `[AutoSwitch] hold by notification`, `drop discarded`, `reset discarded` 줄에 글자 수를 남긴다. 단어가 바뀌지 않았으면 그 시각의 이 줄들부터 본다.

학습 기록은 다음 이름으로 남긴다.

- `[Stats] learn`, `forget`: 고친 단어를 `learned.txt`에 적었다, 배운 결과를 고쳐 그 줄을 지웠다.

그 밖의 이름(`resend-delete`, `settle-timeout`, `late-sentinel` 등)은 지우고 다시 쓰는 과정을 진단하는 데 쓰고, [docs/auto-switch.org](docs/auto-switch.org)에 설명이 있다. 날짜별로 세려면 다음 명령을 쓴다.

```bash
rg -o "^\[[0-9-]+ .*\[Stats\] [a-z-]+" ~/Library/Logs/Sime.log | awk '{print substr($1,2), $NF}' | sort | uniq -c
```

## 개발

### 직접 빌드해 설치

Xcode와 `Apple Development` 서명 인증서가 필요하다. 인증서는 Xcode 설정의 Accounts에서 만든다.

```bash
git clone https://github.com/devsunb/sime.git
cd sime
sh build.sh   # 검사, Release 빌드, 서명, ~/Library/Input Methods/Sime.app 에 설치
```

새 판으로 바꿀 때도 `sh build.sh`만 다시 실행한다. 같은 인증서로 서명하므로 다시 빌드해도 손쉬운 사용 권한이 유지된다. 어느 단계든 실패하면 이미 설치된 Sime는 그대로 남는다. Homebrew로 설치한 Sime와는 서명 인증서가 달라서, 둘 사이를 바꾸면 손쉬운 사용 권한을 다시 켜야 한다. 릴리스에 쓰는 `Developer ID Application` 인증서가 있으면 `SIME_SIGN_IDENTITY="Developer ID Application" sh build.sh`로 설치해 권한을 유지한다.

### 검사

검사는 `./check`로 돌린다. `build.sh`도 이 검사가 통과해야 빌드와 설치로 넘어간다. 검사가 하는 일은 다음과 같다.

- 주석, 테스트 대상의 소스 목록, 알림 이름을 정적으로 검사한다(`scripts/check_static.py`).
- 서명과 설치 단계(`scripts/install.sh`)를 임시 폴더에서 시험한다.
- 전체 테스트를 돌린다. 테스트 구성은 [SimeTests/README.md](SimeTests/README.md)에 있다.
- 장면 페이지(`docs/auto-switch.html`)의 데이터가 지금 엔진과 같은지 본다.

`./check --full`은 빈 DerivedData에서 빌드해 같은 검사를 한다.

### 릴리스

`./check`는 입력기 컨트롤러와 화면 표시를 시험하지 않으므로, 화면에 보이는 변경은 직접 빌드한 판을 설치해 눈으로 확인한 뒤 릴리스한다.

릴리스는 `scripts/release.sh <버전>`으로 한다. universal 빌드, `Developer ID Application` 인증서로 서명, 공증, GitHub Release 업로드, tap 저장소(`devsunb/homebrew-tap`)의 cask 갱신까지 한 번에 한다.

처음 한 번은 공증에 쓸 인증 정보를 키체인에 저장한다. 비밀번호는 Apple ID의 앱 암호를 쓰고, 명령이 물을 때 넣는다.

```bash
xcrun notarytool store-credentials devsunb --apple-id <Apple ID> --team-id <팀 ID>
```

GitHub Release는 `gh`의 활성 계정으로 올린다. 활성 계정이 `devsunb`가 아니면 이 명령에만 그 계정의 토큰을 준다. 공증을 기다리느라 십여 분 걸릴 수 있다.

```bash
GH_TOKEN="$(gh auth token --user devsunb)" sh scripts/release.sh <버전>
```

tap 저장소는 이 저장소 옆 폴더(`../homebrew-tap`)에서 찾고, 다른 곳이면 `SIME_TAP_DIR`로 정한다. `SIME_RELEASE_PUBLISH=0`이면 빌드, 서명, 공증까지만 하고 `build/release`에 결과를 남긴다.

## 만든 배경

컴퓨터를 오래 쓰다 보니 목, 허리, 손목을 다칠까 걱정이 되었다. 같은 글자를 더 적은 움직임으로 빨리 치면 몸의 부담도 줄어들 것 같아 스플릿 키보드와 입력기에 관심이 생겼고, 한글 자판 중에서는 세벌식 모아치기-e 자판에 끌렸다.

macOS에서는 날개셋 입력기를 쓸 수 없다. 구름 입력기와 Karabiner-Elements로 구현된 자판도 써 봤지만 이어치기(낱자를 차례로 치기), 모아치기(한 글자의 낱자를 한꺼번에 누르기), 약어 가운데 일부가 원하는 대로 동작하지 않았다.

그러다 세벌식 다음 카페에서 숨통 님이 macOS 용 세벌식 입력기인 [팥알 입력기](https://github.com/soomtong/patim)를 만드셨다는 [게시물](https://cafe.daum.net/3bulsik/623N/324)을 보았다. 팥알 입력기에 세모이 자판을 더해 보려다 어려움을 느꼈고, 팥알 입력기 README가 참고한 나빌 입력기 for 맥의 코드를 읽어 보니 거기서 출발하는 편이 더 쉬울 것 같았다.

## 참고한 프로젝트

- [나빌 입력기 for 맥](https://github.com/navilera/NavilIMEforMac): 한글 오토마타 코드 (GPL-3.0)
- [soomtong/patim](https://github.com/soomtong/patim)
- [rime/squirrel](https://github.com/rime/squirrel)
