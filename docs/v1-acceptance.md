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
| 4 | name7이 처리하는 입력칸에서 Caps Lock 때문에 대문자가 되지 않는다 | PASS. 비밀번호 칸은 사용자 결정으로 macOS 기본 동작을 따른다(#31) |
| 5 | 여러 앱에서 똑같이 동작한다 | TextEdit, Safari, 터미널, VS Code PASS. 카카오톡, Notion은 사용자 결정으로 v1 확인에서 뺐다 |

## 1·3. 전환 직후 글자, 조합 중 전환

| 앱 | 결과 | 근거 |
|---|---|---|
| TextEdit | `한글dkssud 하a` | 접근성으로 읽은 본문 |
| Safari(텍스트 상자) | `한글dkssud 하a` | 접근성으로 읽은 본문 |
| 터미널 | `한글dkssud 하a` | 화면 캡처(터미널 글꼴이 한글을 두 칸 너비로 그려 `한글 dkssud`처럼 보인다) |
| VS Code | `한글dkssud 하a` | 화면 캡처(#24 수정 뒤) |

## 2. 한 번 누르면 한 번 전환

- **실제 키보드(#20 수정 빌드)**: Caps Lock을 33번 눌렀을 때 로그에 `down=true tap` 33줄과 전환 33번이 찍혔다. 손을 뗄 때 들어오는 이벤트는 모두 `ignored`였다. 가장 빠른 간격은 61ms였고, 33번 모두 정확히 한 번씩 전환됐다. 사용자가 `gksrmf` / Caps Lock / `gksrmf` / Caps Lock / `gksrmf`로 한/영이 번갈아 나오는 것을 확인했다.
- **합성 연타(TextEdit)**: 60ms 간격으로 10번 누르는 구간을 포함해 13번 누르는 동안 탭 13번, 전환 13번이었다.
- **VS Code**: VS Code는 Caps Lock 한 번을 입력기에 15~30ms 간격으로 두 번 보낸다. 고친 뒤(#24) 로그는 누를 때마다 `hid=N … tap` 다음에 같은 카운터의 `hid=N … duplicate`를 보여 주고, 전환은 한 번만 일어난다.
- 찾아서 고친 버그: 실제 키를 뗄 때 들어오는 이벤트까지 세던 문제(#20), VS Code가 같은 누름을 두 번 보내는 문제(#24).

## 4. Caps Lock 때문에 대문자가 되지 않음

- 시스템 Caps Lock 잠금을 IOKit으로 강제로 켠 상태에서 영어 모드로 `abc`를 치면 `abc`(소문자)가 들어갔다. 입력기는 로그에 `system lock released`를 남기고 시스템 잠금을 바로 껐다(`IOHIDGetModifierLockState` = false).
- 비밀번호 칸: macOS는 보안 입력 중에 모든 입력기를 건너뛰므로 Caps Lock이 맥 기본 대문자 잠금으로 동작한다. #27에서 시스템 잠금을 50ms마다 끄는 감시 장치를 넣었지만, 그 장치가 일반 입력칸의 Caps Lock 누름을 놓치게 만들어(감시 장치 빌드에서 44번, 없는 빌드에서 0번) #31에서 뺐다. 비밀번호 칸이 macOS 기본 동작을 따르는 것은 사용자 결정이다. 그 칸을 벗어나면 name7이 잠금을 끄므로 일반 입력칸은 영향을 받지 않는다.
- 비밀번호 칸에서는 한글이 쳐지지 않고 영어로 쳐진다. macOS가 모든 타사 입력기를 막는 것으로, 애플 두벌식도 같다.

## 5. 앱별

| 앱 | 결과 |
|---|---|
| TextEdit | PASS |
| Safari | PASS |
| 터미널 | PASS |
| VS Code | PASS(#24 수정 뒤) |
| 카카오톡 | v1 확인에서 뺌: 로그아웃 상태였고, 사용자가 "빼고 v1 완료"로 결정했다 |
| Notion(웹) | v1 확인에서 뺌: Safari에서 로그인 안 됨, 사용자 결정은 위와 같다. Safari 자체는 PASS |

## 설치와 입력 메뉴

- **설치** 버튼 한 번으로 `~/Library/Input Methods` 복사, 입력 소스 등록, 켜기까지 된다(관리자 암호, 권한 창 없음). 여러 번 눌러도 입력 소스가 중복되지 않는다(#4).
- macOS 26은 사용자가 시스템 설정 > 키보드 > 입력 소스 편집…에서 직접 추가해야 입력 메뉴에 보여 준다(#16). 컴퓨터 유즈로 이 경로를 따라가 사용자가 **추가**를 누른 뒤 입력 메뉴에 ABC, name7, 두벌식이 보이는 것을 확인했다.

## 메뉴 막대 표시와 팝업 (#7)

Caps Lock 두 번: 메뉴 막대 표시가 A → 한으로 바뀌고, TextEdit 커서 바로 아래에 A, 한 팝업이 떴다. TextEdit은 계속 앞에 있었다.

## 길게 눌러 대문자 고정 (#8, 선택 기능)

- 옵션을 끈 상태: 입력기가 입력 모니터링 권한을 묻지 않는다.
- 규칙(#28, 사용자 결정): 한국어에서 길게 누르면 영어로 바뀌고 대문자 고정이 켜진다. 영어에서 길게 누르면 고정이 켜지거나 꺼지고 영어는 그대로다. 짧게 눌러 언어를 바꾸면 고정은 풀린다.
- 사용자가 입력 모니터링을 허용한 뒤 실제 키보드로 확인했다(PASS). 로그에 `IOHIDCheckAccess(ListenEvent) = 0`, `long press monitor started`, 그리고 길게 누를 때마다 `hid release …longPress` 뒤 `reason capsLockLongPress`가 찍혔다.
- 입력 모니터링 허용이 없으면 입력 메뉴 항목에 "(입력 모니터링 허용 필요)"가 붙고, 누르면 설정이 열린다.
- 입력기를 새로 빌드하면 서명이 바뀌어(ad-hoc 서명) 예전 허용이 적용되지 않는다. macOS가 다시 묻지는 않고 메뉴 항목에 "(입력 모니터링 허용 필요)"가 붙는다. 입력 모니터링 목록의 예전 Name7InputMethod를 지우고 `~/Library/Input Methods/Name7InputMethod.app`을 다시 추가해야 한다.

## 한글 조합 (완성형 11,172자)

`swift test --package-path Name7Core`의 왕복 테스트가 U+AC00..U+D7A3 11,172자를 모두 두벌식 키 입력으로 넣었다 빼서 같은 글자로 돌려받는다.

## 사용자가 직접 확인할 것

- 카카오톡, Notion: 사용자 결정으로 v1 확인에서 뺐다. 로그인한 뒤 위 공통 시나리오를 쳐 보면 된다.

## #42 이후 바뀐 점 (2026-12-11)

이 문서의 Caps Lock 절(keyCode 57 `flagsChanged`, `hid=N … tap`/`duplicate` 로그, `system lock released`)과 길게 누르기 절의 입력 모니터링 내용은 #42 이전 빌드의 기록이다. #42부터 name7이 선택된 동안 Caps Lock은 키보드 매핑으로 F18이 되고, name7은 F18을 시스템 단축키로 받는다. 입력 모니터링은 쓰지 않는다.

실제 키보드(사용자, 내장 키보드)로 확인한 결과:

- 메모장·터미널에서 누름 17번에 `caps key press` 17줄, `caps key release` 17줄, 전환 17번. 2ms 잠금 감시가 본 F18 누름도 17번이었다.
- 짧게 눌러 바꿀 때 Caps Lock 잠금(불)은 한 번도 켜지지 않았다. 잠금은 길게 눌러 대문자 고정이 켜진 두 구간(2.03초, 0.66초)에만 켜졌고, 짧게 눌러 한글로 바꾸는 순간 꺼졌다.
- 길게 누르기 4번이 모두 0.5초 시점에 처리됐다(`caps key hold reached the threshold`). 입력 모니터링 허용은 없었다.
- 두벌식을 고르면 `hidutil property --matching keyboard --get UserKeyMapping`이 빈 목록이 되고, name7을 다시 고르면 Caps Lock → F18 항목이 돌아왔다.
- F18을 입력기 키 이벤트로 받던 중간 빌드는 keyUp을 한 번도 받지 못했고, Ghostty 기반 터미널(cmux)에 F18 문자열이 들어갔다. 시스템 단축키로 바꾼 뒤에는 둘 다 사라졌다.
