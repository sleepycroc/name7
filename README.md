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

## 설치와 제거

1. `name7.app`을 연다.
2. **설치**를 누른다. 입력기를 `~/Library/Input Methods`에 복사하고, 입력 소스 등록, 켜기, 선택까지 한 번에 한다. 관리자 암호는 필요 없다.
3. 처음 설치하면 "입력 메뉴에 표시: 직접 추가 필요"가 뜨고 추가 안내가 나온다. 안내대로 name7을 입력 메뉴에 추가한다.
   1. 앱의 **키보드 설정 열기**를 누른다.
   2. 텍스트 입력의 입력 소스 옆 **편집…**을 누른다.
   3. 목록에 name7이 있으면 name7을 고르고 **−**를 눌러 뺀다.
   4. 왼쪽 아래 **+**를 누르고 한국어에서 name7을 고른 뒤(검색창에 name7을 쳐도 된다) **추가**를 누른다.
4. 추가하면 앱이 이를 알아차리고 name7을 선택한 뒤 "설치했습니다"를 띄운다. 입력기 파일, 입력 소스 등록, 입력 메뉴에 표시, 현재 입력 소스가 모두 체크되면 끝이다.

macOS 26은 `~/Library/Input Methods`에 설치한 서드파티 입력기를 사용자가 시스템 설정에서 직접 추가해야 메뉴 막대의 입력 메뉴에 보여 준다. 앱이 코드로 켜면 macOS는 성공이라고 답하고 시스템 설정의 입력 소스 목록에도 name7을 보여 주지만, 입력 메뉴에는 없고 골라도 다른 입력 소스로 돌아간다. 이미 목록에 있는 name7은 뺐다가 다시 추가해야 입력 메뉴에 나타났다. 그래서 앱은 새 프로세스에서 다시 읽은 결과가 네 단계를 모두 확인해야 "설치했습니다"라고 띄우고, 아니면 멈춘 단계를 보여 준다.

**설치**는 여러 번 눌러도 된다. 이미 된 단계는 건너뛰므로 입력 소스 목록에 name7이 중복으로 쌓이지 않는다. 새로 빌드한 입력기는 다시 **설치**를 누르면 교체되고, 실행 중이던 예전 입력기는 종료된다.

시스템 옵션 "Caps Lock 키로 ABC 입력 소스 전환"이 켜져 있으면 앱에 경고가 뜬다. **키보드 설정 열기**를 눌러 키보드 설정 > 텍스트 입력 > 입력 소스 편집…에서 이 옵션을 끈다.

지울 때는 **제거**를 누른다. name7이 선택돼 있으면 설치 전에 쓰던 입력 소스로 돌려놓고, 입력 소스를 끄고, 입력기 프로세스를 종료하고, `~/Library/Input Methods/Name7InputMethod.app`을 지운다.

Git conventions: [docs/contributing/git](docs/contributing/git/)
