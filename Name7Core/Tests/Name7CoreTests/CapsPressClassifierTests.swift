import Foundation
import Testing
import Name7Core

private func classify(heldFor duration: TimeInterval, threshold: TimeInterval = 0.5) -> CapsPress? {
    var classifier = CapsPressClassifier(threshold: threshold)
    classifier.press(at: 100)
    return classifier.release(at: 100 + duration)
}

@Test func theDefaultThresholdIsHalfASecond() {
    #expect(CapsPressClassifier().threshold == 0.5)
}

@Test(arguments: [0, 0.05, 0.25, 0.499])
func aPressBelowTheThresholdIsATap(duration: TimeInterval) {
    #expect(classify(heldFor: duration) == .tap)
}

@Test(arguments: [0.5, 0.501, 1, 5])
func aPressAtOrAboveTheThresholdIsALongPress(duration: TimeInterval) {
    #expect(classify(heldFor: duration) == .longPress)
}

@Test func theThresholdIsConfigurable() {
    #expect(classify(heldFor: 0.25, threshold: 0.25) == .longPress)
    #expect(classify(heldFor: 0.24, threshold: 0.25) == .tap)
}

@Test func rapidTapsAreEachClassifiedOnTheirOwn() {
    var classifier = CapsPressClassifier()
    var results: [CapsPress?] = []
    for index in 0..<100 {
        let start = Double(index) * 0.04
        classifier.press(at: start)
        results.append(classifier.release(at: start + 0.02))
    }
    #expect(results == Array(repeating: .tap, count: 100))
}

@Test func tapsAndLongPressesInterleave() {
    var classifier = CapsPressClassifier()
    var results: [CapsPress?] = []
    for (start, held) in [(0.0, 0.125), (0.25, 0.75), (1.0, 0.0625), (1.125, 0.5), (1.75, 0.4375)] {
        classifier.press(at: start)
        results.append(classifier.release(at: start + held))
    }
    #expect(results == [.tap, .longPress, .tap, .longPress, .tap])
}

@Test func aReleaseWithoutAPressIsIgnored() {
    var classifier = CapsPressClassifier()
    #expect(classifier.release(at: 1) == nil)
    classifier.press(at: 2)
    #expect(classifier.release(at: 2.1) == .tap)
    #expect(classifier.release(at: 2.2) == nil)
}

@Test func reachingTheThresholdWhileHeldDecidesALongPressOnce() {
    var classifier = CapsPressClassifier()
    classifier.press(at: 10)
    let first = classifier.reachedThreshold(ofPressAt: 10)
    let second = classifier.reachedThreshold(ofPressAt: 10)
    let release = classifier.release(at: 10.8)
    classifier.press(at: 11)
    let nextPress = classifier.release(at: 11.1)
    #expect(first)
    #expect(!second)
    #expect(release == nil)
    #expect(nextPress == .tap)
}

@Test func theThresholdOfAReleasedOrReplacedPressDecidesNothing() {
    var classifier = CapsPressClassifier()
    classifier.press(at: 10)
    let tap = classifier.release(at: 10.1)
    let afterRelease = classifier.reachedThreshold(ofPressAt: 10)

    classifier.press(at: 11)
    classifier.press(at: 11.3)
    let replaced = classifier.reachedThreshold(ofPressAt: 11)
    let current = classifier.reachedThreshold(ofPressAt: 11.3)
    #expect(tap == .tap)
    #expect(!afterRelease)
    #expect(!replaced)
    #expect(current)
}

@Test func aRepeatedPressRestartsTheOpenPress() {
    var classifier = CapsPressClassifier()
    classifier.press(at: 0)
    classifier.press(at: 0.6)
    #expect(classifier.release(at: 0.7) == .tap)
}
