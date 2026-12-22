# Sime 테스트

테스트 대상(SimeTests)은 앱 소스를 직접 컴파일한다. 앱 모듈(`Sime`)을 import하지 않는다. import하면 빈 DerivedData에서 빌드가 깨지고, `./check`가 막는다.

테스트 폴더는 Xcode의 폴더 동기화 그룹이라, 새 테스트 파일은 이 폴더에 두기만 하면 된다. 앱 소스 파일을 새로 만들면 테스트 대상의 Sources에도 넣는다. 빠지면 `./check`가 알린다.

설정(`OptHandler`)은 테스트에서 따로 둔 도메인(`dev.sunb.inputmethod.sime.tests`)을 비우고 쓴다. 로그는 임시 폴더의 `Sime-tests.log`에 쓴다.

## 돌리기

```bash
./check          # 전체 테스트와 장면 데이터 비교
./check --full   # 빈 DerivedData에서 빌드해 같은 검사
```

## 파일

| 파일 | 대상 |
|------|------|
| `HangulCharacterTests.swift` | 자모 값과 호환 자모 매핑 |
| `CompositionTests.swift` | Composition과 Automata 조합 |
| `KeyboardDubeolTests.swift` | 두벌식 자판. 자판 테스트가 함께 쓰는 가짜 시계(`FakeClock`)가 있다 |
| `KeyboardSemoiTests.swift` | 세모이 자판, 약어, 입력 간격. 가짜 시계로 돈다 |
| `HangulTests.swift` | Hangul의 process, backspace, flush, 자판 전환 |
| `AutoSwitchTests.swift` | 한영 자동 판정(Detector), 세션(Session), 고쳐 쓰기(KeystrokeRewriter), 켜진 입력기 차례(ActivationStack), 미리 친 명령(Typeahead, ShellTTY, ShellOrigin) |
| `BoundaryWaitTests.swift` | 경계 키 기다림(BoundaryWaiter)의 시간 제한과 차례. 가짜 시계와 타이머로 돈다 |
| `../scripts/test_sime_zsh.py` | zsh 통합 파일(`Sime/sime.zsh`)을 pty의 zsh에서 돌린다. `./check`가 그 파일이나 zsh가 바뀌었을 때만 돌린다 |
| `AutoSwitchTraceExport.swift` | 장면 페이지의 데이터를 뽑는다. 환경 변수(`SIME_TRACE_OUT`)가 있을 때만 돈다 |

## 실제 앱에서 확인

합성 키(CGEvent)로 Raycast에서 확인할 때 알아 둘 동작이다.

- 입력 칸은 Esc로 비운다. 한 번 더 누르면 루트 검색으로 돌아가고, 루트에서 누르면 창이 닫힌다.
- Cmd+A는 전체 선택하지 않고 a를 넣는다. Cmd 키 누름을 함께 보내도 같다.
- 딥링크(`raycast://extensions/...`)로 명령을 열면 Raycast가 확인 창을 띄우고, 거기서 항상 열기를 고르면 다시 묻지 않는다. 명령은 루트 검색에서 이름을 쳐서 연다.

## 알려진 문제

- 2026-12-22에 `./check` 한 번에서 `MarkerKeyTests.testFlipKeyOnAMarkerKeyIsOff`가 `("80") is not equal to ("-1")`로 실패했고, 바로 다시 돌리니 통과했다. 원인은 찾지 않았다. 다시 실패하면 테스트 프로세스 여러 개가 같은 설정 도메인을 함께 쓰는지부터 본다.

## 테스트하지 않는 곳

- `SimeInputController.swift`: InputMethodKit과 이벤트 탭에 묶여 있다.
- `AppDelegate.swift`, `Main.swift`: 앱 생명주기
