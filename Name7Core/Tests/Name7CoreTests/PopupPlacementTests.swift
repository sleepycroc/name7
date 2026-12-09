import CoreGraphics
import Testing
import Name7Core

struct PopupPlacementTests {
    let size = CGSize(width: 40, height: 30)
    let visibleFrame = CGRect(x: 0, y: 25, width: 1440, height: 850)

    @Test func goesBelowTheCaretLeftAligned() {
        let caret = CGRect(x: 300, y: 500, width: 1, height: 18)
        let frame = PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame)
        #expect(frame == CGRect(x: 300, y: 500 - PopupPlacement.gap - 30, width: 40, height: 30))
    }

    @Test func flipsAboveTheCaretNearTheBottomEdge() {
        let caret = CGRect(x: 300, y: 40, width: 1, height: 18)
        let frame = PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame)
        #expect(frame == CGRect(x: 300, y: 58 + PopupPlacement.gap, width: 40, height: 30))
    }

    @Test func staysInsideTheRightEdge() {
        let caret = CGRect(x: 1430, y: 500, width: 1, height: 18)
        let frame = PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame)
        #expect(frame.maxX == visibleFrame.maxX)
        #expect(visibleFrame.contains(frame))
    }

    @Test func staysInsideTheLeftAndTopEdges() {
        let caret = CGRect(x: -20, y: 900, width: 1, height: 18)
        let frame = PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame)
        #expect(frame.origin == CGPoint(x: 0, y: visibleFrame.maxY - 30))
    }

    @Test func staysInsideWhenTheCaretIsBelowTheVisibleFrame() {
        // A caret under the Dock: flipping above still lands below the visible frame.
        let caret = CGRect(x: 300, y: 2, width: 1, height: 18)
        let frame = PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame)
        #expect(frame.origin == CGPoint(x: 300, y: visibleFrame.minY))
    }
}
