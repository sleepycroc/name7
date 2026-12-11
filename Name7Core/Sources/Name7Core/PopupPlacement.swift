import CoreGraphics

/// Where the mode popup goes, in screen coordinates with the origin at the bottom left (AppKit).
public enum PopupPlacement {
    public static let gap: CGFloat = 4

    /// Puts a popup of `size` just below `caret`, left-aligned with it; when that would cross the
    /// bottom of `visibleFrame` it goes just above the caret instead. The result always stays
    /// inside `visibleFrame`.
    public static func frame(size: CGSize, caret: CGRect, visibleFrame: CGRect) -> CGRect {
        var origin = CGPoint(x: caret.minX, y: caret.minY - gap - size.height)
        if origin.y < visibleFrame.minY {
            origin.y = caret.maxY + gap
        }
        origin.x = clamp(origin.x, lower: visibleFrame.minX, upper: visibleFrame.maxX - size.width)
        origin.y = clamp(origin.y, lower: visibleFrame.minY, upper: visibleFrame.maxY - size.height)
        return CGRect(origin: origin, size: size)
    }

    /// Puts a popup of `size` in the middle of `visibleFrame`.
    public static func centered(size: CGSize, in visibleFrame: CGRect) -> CGRect {
        CGRect(
            origin: CGPoint(x: visibleFrame.midX - size.width / 2, y: visibleFrame.midY - size.height / 2),
            size: size
        )
    }

    private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        max(lower, min(value, upper))
    }
}
