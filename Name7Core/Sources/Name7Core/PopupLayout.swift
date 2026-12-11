import CoreGraphics

/// The popup panel's size and corner radius for a label of a given fitting size.
public struct PopupLayout: Equatable, Sendable {
    public static let horizontalPadding: CGFloat = 16
    public static let verticalPadding: CGFloat = 10
    public static let minimumWidth: CGFloat = 30
    public static let roundedRectRadius: CGFloat = 6
    /// A circle holds text up to this many times its line height wide.
    public static let circleTextWidthFactor: CGFloat = 1.2

    public var size: CGSize
    public var cornerRadius: CGFloat

    public init(size: CGSize, cornerRadius: CGFloat) {
        self.size = size
        self.cornerRadius = cornerRadius
    }

    /// A rounded rectangle is the popup before settings existed. A pill is at least as wide as it is
    /// high. A circle is used only while the text fits in it; wider text gets the pill of the same height.
    public init(fitting text: CGSize, shape: PopupStyle.Shape) {
        let paddedWidth = text.width + Self.horizontalPadding
        let height = text.height + Self.verticalPadding
        switch shape {
        case .roundedRect:
            self.init(size: CGSize(width: max(paddedWidth, Self.minimumWidth), height: height),
                      cornerRadius: Self.roundedRectRadius)
        case .circle where text.width <= text.height * Self.circleTextWidthFactor:
            let diameter = max(paddedWidth, height)
            self.init(size: CGSize(width: diameter, height: diameter), cornerRadius: diameter / 2)
        case .pill, .circle:
            self.init(size: CGSize(width: max(paddedWidth, height), height: height), cornerRadius: height / 2)
        }
    }
}
