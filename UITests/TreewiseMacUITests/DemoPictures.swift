import AppKit

/// The pictures the demo videos lay over a scene (ADR 0158): a caption that says what
/// happens, and a terminal window as the user's command opens it, drawn without the Mac's
/// own prompt, user name or account. Drawn at twice their size, as the screen recording's
/// pixels are.
@MainActor
enum DemoPictures {
    /// A picture and its size in points.
    struct Picture {
        let png: Data
        let size: CGSize
    }

    /// The pixels in a point of the screen recording.
    private static let scale: CGFloat = 2

    // MARK: - Caption

    /// The space between a caption and the foot of the window.
    static let captionMargin: CGFloat = 48
    private static let captionFont = NSFont.systemFont(ofSize: 18, weight: .semibold)
    private static let captionPadding = CGSize(width: 18, height: 10)
    private static let captionBackground = NSColor(white: 0.08, alpha: 0.78)

    /// White text on a dark, rounded band, as a video's subtitle.
    static func caption(_ text: String) -> Picture {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: captionFont, .foregroundColor: NSColor.white,
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let size = CGSize(
            width: ceil(textSize.width + captionPadding.width * 2),
            height: ceil(textSize.height + captionPadding.height * 2))
        return draw(size) {
            let band = NSBezierPath(
                roundedRect: CGRect(origin: .zero, size: size), xRadius: size.height / 2,
                yRadius: size.height / 2)
            captionBackground.setFill()
            band.fill()
            (text as NSString).draw(
                at: CGPoint(x: captionPadding.width, y: captionPadding.height),
                withAttributes: attributes)
        }
    }

    // MARK: - Terminal

    /// The space between the terminal and the window's edge.
    static let terminalInset: CGFloat = 40
    private static let terminalSize = CGSize(width: 640, height: 400)
    private static let titleBarHeight: CGFloat = 28
    private static let cornerRadius: CGFloat = 10
    private static let lineHeight: CGFloat = 18
    private static let inset: CGFloat = 14
    private static let mono = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    private static let monoBold = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .bold)
    private static let background = NSColor(white: 0.11, alpha: 1)
    private static let titleBar = NSColor(white: 0.17, alpha: 1)
    private static let border = NSColor(white: 0.3, alpha: 1)
    private static let dim = NSColor(white: 0.58, alpha: 1)
    private static let bright = NSColor(white: 0.93, alpha: 1)
    /// Claude Code's accent, for its spark.
    private static let accent = NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1)
    private static let lights = [
        NSColor(red: 1, green: 0.37, blue: 0.34, alpha: 1),
        NSColor(red: 1, green: 0.74, blue: 0.18, alpha: 1),
        NSColor(red: 0.16, green: 0.78, blue: 0.25, alpha: 1),
    ]

    /// A dark Terminal window in `folder` running `command` as Claude Code starts in it:
    /// the line Treewise writes before the command, Claude Code's header and its prompt.
    static func terminal(command: String, folder: String) -> Picture {
        let size = terminalSize
        return draw(size) {
            drawWindow(size, title: "Treewise — ✳ Claude Code — \(command) — 80×24")
            var line = titleBarHeight + inset
            text("▸ \(command)", at: CGPoint(x: inset, y: line), font: mono, color: dim)
            line += lineHeight * 2
            text("✻", at: CGPoint(x: inset, y: line), font: monoBold, color: accent)
            text("Claude Code", at: CGPoint(x: inset + 20, y: line), font: monoBold, color: bright)
            line += lineHeight
            text(folder, at: CGPoint(x: inset + 20, y: line), font: mono, color: dim)
            let prompt = size.height - inset - lineHeight * 2.5
            rule(at: prompt - lineHeight * 0.5, width: size.width)
            text("❯", at: CGPoint(x: inset, y: prompt), font: monoBold, color: bright)
            text(
                "Try \"write a test for FileTreeView.swift\"",
                at: CGPoint(x: inset + 20, y: prompt),
                font: mono, color: dim)
            rule(at: prompt + lineHeight * 1.5, width: size.width)
        }
    }

    private static func drawWindow(_ size: CGSize, title: String) {
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
        let window = NSBezierPath(roundedRect: frame, xRadius: cornerRadius, yRadius: cornerRadius)
        background.setFill()
        window.fill()
        NSGraphicsContext.saveGraphicsState()
        window.addClip()
        titleBar.setFill()
        CGRect(x: 0, y: 0, width: size.width, height: titleBarHeight).fill()
        NSGraphicsContext.restoreGraphicsState()
        border.setStroke()
        window.stroke()
        for (index, color) in lights.enumerated() {
            color.setFill()
            NSBezierPath(
                ovalIn: CGRect(
                    x: 10 + CGFloat(index) * 20, y: titleBarHeight / 2 - 6, width: 12, height: 12)
            ).fill()
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: dim,
        ]
        let width = (title as NSString).size(withAttributes: attributes).width
        (title as NSString).draw(
            at: CGPoint(x: (size.width - width) / 2, y: 6), withAttributes: attributes)
    }

    private static func text(_ string: String, at point: CGPoint, font: NSFont, color: NSColor) {
        (string as NSString).draw(
            at: point, withAttributes: [.font: font, .foregroundColor: color])
    }

    private static func rule(at y: CGFloat, width: CGFloat) {
        NSColor(white: 0.35, alpha: 1).setFill()
        CGRect(x: inset, y: y, width: width - inset * 2, height: 1).fill()
    }

    // MARK: - Drawing

    /// Draws `size` points at twice the pixels with `body`, its origin at the top left, as
    /// a PNG.
    private static func draw(_ size: CGSize, _ body: () -> Void) -> Picture {
        let pixels = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)
        guard let pixels, let context = NSGraphicsContext(bitmapImageRep: pixels) else {
            return Picture(png: Data(), size: size)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(
            cgContext: context.cgContext, flipped: true)
        context.cgContext.translateBy(x: 0, y: size.height * scale)
        context.cgContext.scaleBy(x: scale, y: -scale)
        body()
        NSGraphicsContext.restoreGraphicsState()
        return Picture(
            png: pixels.representation(using: .png, properties: [:]) ?? Data(), size: size)
    }
}
