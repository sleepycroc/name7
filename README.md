# name7

Caps Lock으로 한/영을 바로 바꾸는 macOS 입력기 (InputMethodKit, Swift).

## 빌드와 테스트

macOS 15 이상, Xcode 26 이상이 필요하다.

```sh
swift test --package-path Name7Core
xcodebuild -project name7.xcodeproj -scheme name7 -configuration Debug -derivedDataPath build/dd build
```

빌드 결과는 `build/dd/Build/Products/Debug/name7.app`이고, 입력기 `Name7InputMethod.app`은 그 안의 `Contents/Resources`에 들어 있다.
구조는 [docs/architecture.md](docs/architecture.md)에 있다.

## CI

[`.github/workflows/build-and-test.yml`](.github/workflows/build-and-test.yml)이 모든 PR과 `main` 푸시에서 `macos-26-intel` 러너로 돈다 (arm64 `macos-26` 러너는 자리가 없어 작업을 받지 못했다).
설치된 Xcode 중 26 이상의 가장 새 버전을 골라 위의 두 명령(`swift test`, `xcodebuild ... build`)을 그대로 실행하고, 둘 다 통과해야 `macOS build and test` 체크가 초록색이 된다.
같은 브랜치에 새 커밋이 올라오면 진행 중인 실행은 취소된다. 액션은 커밋 SHA로 고정한다.

## 사용법

- **Caps Lock을 짧게 누르면** 한/영이 바뀐다. 누른 바로 다음 글자부터 새 언어로 들어가고, 한 번 누르면 정확히 한 번 바뀐다. 조합 중인 글자는 먼저 확정된다.
- 영어 대문자는 Shift로 친다. Caps Lock은 대문자를 만들지 않는다.
- 메뉴 막대에 현재 모드(`한` / `A`)가 보이고, 바뀔 때마다 커서 아래에 잠깐 팝업이 뜬다.
- 한/영 상태는 모든 앱에서 같고, 마지막 상태를 이어 쓴다.
- 한글은 표준 두벌식이다. 백스페이스는 조합 중이면 자모 단위로 지운다. ⌘·⌃ 단축키는 한글 모드에서도 그대로 동작한다.
- 비밀번호 칸에서는 macOS가 입력기를 건너뛰므로 영어로 쳐지는 게 정상이다.
- 실제 앱에서 확인한 결과는 [docs/v1-acceptance.md](docs/v1-acceptance.md)에 있다.

## 설치와 제거

1. `name7.app`을 연다.
2. **설치**를 누른다. 입력기를 `~/Library/Input Methods`에 복사하고, 입력 소스 등록과 켜기까지 한다. 관리자 암호는 필요 없다. 창의 상태 표시에서 입력기 파일, 입력 소스 등록, 입력 소스 켜짐이 체크되면 설치는 끝난 것이다.
3. 메뉴 막대의 입력 메뉴에서 name7을 고른다. 입력 메뉴에 name7이 보이지 않으면 앱 창의 안내대로 추가한다.
   1. **키보드 설정 열기**를 누른다.
   2. 텍스트 입력의 입력 소스 옆 **편집…**을 누른다.
   3. 목록에 name7이 있는데 입력 메뉴에는 없으면 name7을 고르고 **−**를 눌러 뺀다.
   4. 왼쪽 아래 **+**를 누르고 한국어에서 name7을 고른 뒤(검색창에 name7을 쳐도 된다) **추가**를 누른다.
   5. 입력 메뉴에서 name7을 고른다.

macOS 26은 `~/Library/Input Methods`에 설치한 입력기를 사용자가 시스템 설정에서 직접 추가해야 입력 메뉴에 보여 준다. 앱이 코드로 켜면 macOS는 성공이라고 답하고 입력 소스 목록에도 name7을 보여 주지만, 입력 메뉴에는 없고 골라도 다른 입력 소스로 돌아간다. 이때와 사용자가 추가한 뒤를 권한 없이 읽을 수 있는 값(TIS, 입력 소스 설정)으로는 구별할 수 없어서, 앱은 입력 메뉴에 name7이 있는지나 선택됐는지를 표시하지 않고 설치 뒤에는 늘 위 안내를 보여 준다. 메뉴를 직접 읽으려면 손쉬운 사용 권한이 필요한데, v1은 권한을 요구하지 않는다.

**설치**는 여러 번 눌러도 된다. 이미 된 단계는 건너뛰므로 입력 소스 목록에 name7이 중복으로 쌓이지 않는다. 새로 빌드한 입력기는 다시 **설치**를 누르면 교체되고, 실행 중이던 예전 입력기는 종료된다.

시스템 옵션 "Caps Lock 키로 ABC 입력 소스 전환"이 켜져 있으면 앱에 경고가 뜬다. **키보드 설정 열기**를 눌러 키보드 설정 > 텍스트 입력 > 입력 소스 편집…에서 이 옵션을 끈다.

지울 때는 **제거**를 누른다. 현재 입력 소스가 name7이면 설치할 때 쓰던 입력 소스로 돌려놓고(그 입력 소스가 없으면 두벌식, ABC, 다른 아무 입력 소스 순으로 고른다), 입력 소스를 끄고, 입력기 프로세스를 종료하고, `~/Library/Input Methods/Name7InputMethod.app`을 지운다.

## 길게 눌러 대문자 고정 (선택)

Caps Lock은 짧게 누르면 한/영을 바꾸고, 기본으로는 대문자는 Shift로만 입력한다.
메뉴 막대의 입력 메뉴에서 name7을 고른 상태로 **길게 눌러 대문자 고정**을 켜면, Caps Lock을 0.5초 이상 눌렀다 뗄 때 방금 한 한/영 전환은 취소되고 영문 대문자 고정이 켜지거나 꺼진다.

이 옵션은 "입력 모니터링" 권한이 필요하다. 처음 켤 때 macOS가 권한을 묻는다. 허용한 뒤에는 메뉴에서 옵션을 한 번 껐다 다시 켠다. 이미 거부했다면 시스템 설정 > 개인정보 보호 및 보안 > 입력 모니터링에서 `Name7InputMethod`를 켠다.
옵션을 끈 상태로는 권한을 묻지 않고, 한/영 전환은 권한 없이 그대로 동작한다.

Git conventions: [docs/contributing/git](docs/contributing/git/)
