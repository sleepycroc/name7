import Testing
import Name7Core

private let source = CapsLockKeyMapping.sourceKey
private let destination = CapsLockKeyMapping.destinationKey
private let rightCommandToOption: CapsLockKeyMapping.Entry = [source: 0x7_0000_00E7, destination: 0x7_0000_00E6]
private let capsLockToEscape: CapsLockKeyMapping.Entry = [source: 0x7_0000_0039, destination: 0x7_0000_0029]

@Test func addingMapsCapsLockToF18() {
    #expect(CapsLockKeyMapping.adding(to: []) == [[source: 0x7_0000_0039, destination: 0x7_0000_006D]])
}

@Test func addingKeepsTheUsersOwnEntries() {
    #expect(CapsLockKeyMapping.adding(to: [rightCommandToOption]) == [rightCommandToOption, CapsLockKeyMapping.entry])
}

@Test func addingTwiceAddsOneEntry() {
    let once = CapsLockKeyMapping.adding(to: [rightCommandToOption])!
    #expect(CapsLockKeyMapping.adding(to: once) == once)
}

@Test func aUsersOwnCapsLockMappingWins() {
    #expect(CapsLockKeyMapping.adding(to: [capsLockToEscape, rightCommandToOption]) == nil)
}

@Test func removingTakesOutOnlyName7sEntry() {
    let mapped = CapsLockKeyMapping.adding(to: [rightCommandToOption])!
    #expect(CapsLockKeyMapping.removing(from: mapped) == [rightCommandToOption])
}

@Test func removingLeavesOtherMappingsAlone() {
    #expect(CapsLockKeyMapping.removing(from: [capsLockToEscape, rightCommandToOption]) == [capsLockToEscape, rightCommandToOption])
    #expect(CapsLockKeyMapping.removing(from: []) == [])
}
