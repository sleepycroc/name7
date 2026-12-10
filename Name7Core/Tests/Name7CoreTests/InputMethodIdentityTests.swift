import Testing
import Name7Core

@Test func connectionNameFollowsTheBundleIdentifierConvention() {
    #expect(InputMethodIdentity.connectionName == InputMethodIdentity.bundleIdentifier + "_Connection")
}

@Test func everyInputModeIsFoundByItsOwnIdentifierOnly() {
    #expect(InputMode.korean.identifier == "io.github.sleepycroc.inputmethod.name7.korean")
    #expect(InputMode.english.identifier == "io.github.sleepycroc.inputmethod.name7.english")
    for mode in InputMode.allCases {
        #expect(InputMode(identifier: mode.identifier) == mode)
    }
    #expect(InputMode(identifier: InputMethodIdentity.bundleIdentifier) == nil)
    #expect(InputMode(identifier: "com.apple.keylayout.ABC") == nil)
}
