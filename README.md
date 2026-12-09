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

Git conventions: [docs/contributing/git](docs/contributing/git/)
