// Draws the template input-mode icon: usage `swift tools/icon/make-input-mode-icon.swift Name7InputMethod/InputModeIcon.tiff`
import AppKit

let points: CGFloat = 16

func representation(scale: Int) -> NSBitmapImageRep {
    let pixels = Int(points) * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: points, height: points)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.black.setStroke()
    let frame = NSRect(x: 1.5, y: 1.5, width: points - 3, height: points - 3)
    let outline = NSBezierPath(roundedRect: frame, xRadius: 3, yRadius: 3)
    outline.lineWidth = 1.2
    outline.stroke()
    let digit = NSAttributedString(string: "7", attributes: [
        .font: NSFont.systemFont(ofSize: 11, weight: .bold),
        .foregroundColor: NSColor.black,
    ])
    let size = digit.size()
    digit.draw(at: NSPoint(x: (points - size.width) / 2, y: (points - size.height) / 2))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let image = NSImage(size: NSSize(width: points, height: points))
image.addRepresentation(representation(scale: 1))
image.addRepresentation(representation(scale: 2))
try image.tiffRepresentation!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
