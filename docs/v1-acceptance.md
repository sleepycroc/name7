# v1 수락 검증

v1 사양의 합격 조건 다섯 가지를 설치된 입력기에서 실제로 확인한 기록이다.
환경: macOS 26.6.2, Xcode 27.2, Apple Silicon MacBook Pro 내장 키보드. 확인 날짜: 2026-12-10.

## 확인 방법

- **실제 키보드**: 사용자가 직접 친 결과와 입력기 로그(`log stream --predicate 'subsystem == "io.github.sleepycroc.name7"'`)를 함께 본다.
- **합성 입력**: Caps Lock은 HID 레벨 CGEvent(`CGEventSource(.hidSystemState)`로 만든 keyCode 57 `flagsChanged`를 `.cghidEventTap`에 보냄)로, 글자 키와 화면 확인은 컴퓨터 유즈(키 입력, 접근성 읽기, 화면 캡처)로 한다. 컴퓨터 유즈의 `press("capslock")`은 키가 실제로 눌린 상태를 만들지 않아 탭으로 세지 않는다(#20 이후 설계대로).
- 공통 시나리오: 한국어에서 `gksrmf` → Caps Lock → `dkssud␣` → Caps Lock → `gk` → Caps Lock → `a`. 기대 결과는 `한글dkssud 하a`이다. 이 한 줄로 조건 1(전환 직후 다음 글자부터 새 언어), 조건 3(조합 중 전환해도 `하`가 남음)을 함께 본다.
- FAIL이 나오면 고친 PR을 머지한 뒤 다시 확인했다.

## 결과 요약

| 조건 | 내용 | 결과 |
|---|---|---|
| 1 | 전환키를 누르고 바로 친 다음 글자부터 새 언어로 들어간다 | PASS |
| 2 | 한 번 누르면 정확히 한 번 전환된다(연타 포함) | PASS |
| 3 | 조합 중에 전환해도 글자를 잃지 않는다 | PASS |
| 4 | Caps Lock 때문에 대문자가 되지 않는다 | PASS |
| 5 | 여러 앱에서 똑같이 동작한다 | TextEdit, Safari, 터미널, VS Code PASS. 카카오톡, Notion은 로그아웃 상태라 사용자 확인 필요 |

## 1·3. 전환 직후 글자, 조합 중 전환

| 앱 | 결과 | 근거 |
|---|---|---|
| TextEdit | `한글dkssud 하a` | 접근성으로 읽은 본문 |
| Safari(텍스트 상자) | `한글dkssud 하a` | 접근성으로 읽은 본문 |
| 터미널 | `한글 dkssud 하a` | 화면 캡처 |
| VS Code | `한글dkssud 하a` | 화면 캡처(#24 수정 뒤) |

## 2. 한 번 누르면 한 번 전환

- **실제 키보드(#20 수정 빌드)**: Caps Lock을 33번 눌렀을 때 로그에 `down=true tap` 33줄과 전환 33번이 찍혔다. 손을 뗄 때 들어오는 이벤트는 모두 `ignored`였다. 31~160ms 간격으로 23번 연속 누른 구간도 23번 전환됐다. 사용자가 `gksrmf` / Caps Lock / `gksrmf` / Caps Lock / `gksrmf`로 한/영이 번갈아 나오는 것을 확인했다.
- **합성 연타(TextEdit)**: 60ms 간격으로 10번 누르는 구간을 포함해 13번 누르는 동안 탭 13번, 전환 13번이었다.
- **VS Code**: VS Code는 Caps Lock 한 번을 입력기에 15~30ms 간격으로 두 번 보낸다. 고친 뒤(#24) 로그는 누를 때마다 `hid=N … tap` 다음에 같은 카운터의 `hid=N … duplicate`를 보여 주고, 전환은 한 번만 일어난다.
- 찾아서 고친 버그: 실제 키를 뗄 때 들어오는 이벤트까지 세던 문제(#20), VS Code가 같은 누름을 두 번 보내는 문제(#24).

## 4. Caps Lock 때문에 대문자가 되지 않음

- 시스템 Caps Lock 잠금을 IOKit으로 강제로 켠 상태에서 영어 모드로 `abc`를 치면 `abc`(소문자)가 들어갔다. 입력기는 로그에 `system lock released`를 남기고 시스템 잠금을 바로 껐다(`IOHIDGetModifierLockState` = false).
- 탭할 때마다 입력기가 시스템 잠금을 끄므로, 입력기를 거치지 않는 비밀번호 칸에서도 잠금 때문에 대문자가 되지 않는다(설계는 `docs/architecture.md`).

## 5. 앱별

| 앱 | 결과 |
|---|---|
| TextEdit | PASS |
| Safari | PASS |
| 터미널 | PASS |
| VS Code | PASS(#24 수정 뒤) |
| 카카오톡 | 확인 못 함: 로그아웃 상태. 로그인 후 위 시나리오를 대화 입력칸에서 쳐 보면 된다(보내지 말 것) |
| Notion(웹) | 확인 못 함: Safari에서 로그인 안 됨. Safari 자체는 PASS |

## 설치와 입력 메뉴

- **설치** 버튼 한 번으로 `~/Library/Input Methods` 복사, 입력 소스 등록, 켜기까지 된다(관리자 암호, 권한 창 없음). 여러 번 눌러도 입력 소스가 중복되지 않는다(#4).
- macOS 26은 사용자가 시스템 설정 > 키보드 > 입력 소스 편집…에서 직접 추가해야 입력 메뉴에 보여 준다(#16). 컴퓨터 유즈로 이 경로를 따라가 사용자가 **추가**를 누른 뒤 입력 메뉴에 ABC, name7, 두벌식이 보이는 것을 확인했다.

## 메뉴 막대 표시와 팝업 (#7)

Caps Lock 두 번: 메뉴 막대 표시가 A → 한으로 바뀌고, TextEdit 커서 바로 아래에 A, 한 팝업이 떴다. TextEdit은 계속 앞에 있었다.

## 길게 눌러 대문자 고정 (#8, 선택 기능)

- 옵션을 끈 상태: 입력기가 입력 모니터링 권한을 묻지 않는다.
- 옵션을 켜고 사용자가 입력 모니터링을 허용한 뒤: `abc` → Caps Lock 1초 → `abc` → Caps Lock 1초 → `abc`가 `abcABCabc`로 나왔다. 로그에 `hid release …longPress` 뒤 `reason capsLockLongPress`(모드는 그대로)가 찍혔다.
- 입력기를 새로 빌드하면 서명이 바뀌어 macOS가 입력 모니터링을 다시 묻는다(ad-hoc 서명).

## 한글 조합 (완성형 11,172자)

`swift test --package-path Name7Core`의 왕복 테스트가 U+AC00..U+D7A3 11,172자를 모두 두벌식 키 입력으로 넣었다 빼서 같은 글자로 돌려받는다.

## 사용자가 직접 확인할 것

- 카카오톡과 Notion에 로그인한 뒤 위 공통 시나리오를 쳐 본다.
- 길게 눌러 대문자 고정을 다시 쓰려면 입력 모니터링을 다시 허용한다(새 빌드마다 필요). 길게 누를 때 커서 아래에 "대문자 고정 켬/끔"이 뜨는지 본다.
