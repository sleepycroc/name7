import Testing
import Name7Core

@Test func connectionNameFollowsTheBundleIdentifierConvention() {
    #expect(InputMethodIdentity.connectionName == InputMethodIdentity.bundleIdentifier + "_Connection")
}
