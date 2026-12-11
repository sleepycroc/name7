import CoreGraphics
import Testing
import Name7Core

struct PopupLayoutTests {
    @Test func aRoundedRectPadsTheTextWithRadiusSix() {
        let layout = PopupLayout(fitting: CGSize(width: 20, height: 18), shape: .roundedRect)
        #expect(layout == PopupLayout(size: CGSize(width: 36, height: 28), cornerRadius: 6))
    }

    @Test func aRoundedRectIsAtLeastThirtyWide() {
        let layout = PopupLayout(fitting: CGSize(width: 8, height: 18), shape: .roundedRect)
        #expect(layout.size == CGSize(width: 30, height: 28))
    }

    @Test func aPillHasHalfItsHeightAsRadius() {
        let layout = PopupLayout(fitting: CGSize(width: 100, height: 18), shape: .pill)
        #expect(layout == PopupLayout(size: CGSize(width: 116, height: 28), cornerRadius: 14))
    }

    @Test func aPillIsAtLeastAsWideAsItIsHigh() {
        let layout = PopupLayout(fitting: CGSize(width: 4, height: 18), shape: .pill)
        #expect(layout == PopupLayout(size: CGSize(width: 28, height: 28), cornerRadius: 14))
    }

    @Test func aCircleWrapsTextThatFits() {
        let layout = PopupLayout(fitting: CGSize(width: 20, height: 18), shape: .circle)
        #expect(layout == PopupLayout(size: CGSize(width: 36, height: 36), cornerRadius: 18))
    }

    @Test func aCircleAroundNarrowTextUsesTheHeight() {
        let layout = PopupLayout(fitting: CGSize(width: 10, height: 18), shape: .circle)
        #expect(layout == PopupLayout(size: CGSize(width: 28, height: 28), cornerRadius: 14))
    }

    @Test func aCircleAtTheWidthLimitStaysACircle() {
        let layout = PopupLayout(fitting: CGSize(width: 24, height: 20), shape: .circle)
        #expect(layout == PopupLayout(size: CGSize(width: 40, height: 40), cornerRadius: 20))
    }

    @Test func aCircleTooNarrowForTheTextBecomesThePillOfTheSameHeight() {
        let text = CGSize(width: 110, height: 18)
        let layout = PopupLayout(fitting: text, shape: .circle)
        #expect(layout == PopupLayout(fitting: text, shape: .pill))
        #expect(layout == PopupLayout(size: CGSize(width: 126, height: 28), cornerRadius: 14))
    }
}
