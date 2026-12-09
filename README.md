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

Git conventions: [docs/contributing/git](docs/contributing/git/)
