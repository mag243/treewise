import UIKit

/// The pictures the tour video lays over its recording (ADR 0179): a caption that says what
/// a step does, a chapter's title, and a ring where a finger touches, as the recording
/// shows no finger.
@MainActor
enum ReviewVideoPictures {
    /// A picture and its size in points.
    struct Picture {
        let png: Data
        let size: CGSize
    }

    /// The pixels in a point of the screen recording.
    private static let scale: CGFloat = 2

    /// The space between a caption and the foot of the screen.
    static let captionMargin: CGFloat = 36
    private static let captionFont = UIFont.systemFont(ofSize: 22, weight: .semibold)
    private static let leadFont = UIFont.systemFont(ofSize: 28, weight: .semibold)
    private static let titleFont = UIFont.systemFont(ofSize: 34, weight: .bold)
    private static let padding = CGSize(width: 22, height: 12)
    private static let band = UIColor(white: 0.2, alpha: 0.92)
    /// A light edge, which sets the band off against the app in dark mode.
    private static let bandEdge = UIColor(white: 1, alpha: 0.35)
    private static let bandEdgeWidth: CGFloat = 1

    private static let ringDiameter: CGFloat = 56
    private static let ringWidth: CGFloat = 4
    private static let ringFill = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 0.28)
    private static let ringLine = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 0.9)

    /// White text on a dark, rounded band with a light edge, as a video's subtitle.
    static func caption(_ text: String) -> Picture { label(text, font: captionFont) }

    /// A caption as it is first read, in the middle of the screen: larger than at the foot.
    static func lead(_ text: String) -> Picture { label(text, font: leadFont) }

    /// A chapter's title, larger than a caption.
    static func title(_ text: String) -> Picture { label(text, font: titleFont) }

    /// A ring around the point a finger touches.
    static func ring() -> Picture {
        let size = CGSize(width: ringDiameter, height: ringDiameter)
        return draw(size) {
            let circle = UIBezierPath(
                ovalIn: CGRect(origin: .zero, size: size).insetBy(
                    dx: ringWidth / 2, dy: ringWidth / 2))
            ringFill.setFill()
            circle.fill()
            ringLine.setStroke()
            circle.lineWidth = ringWidth
            circle.stroke()
        }
    }

    private static func label(_ text: String, font: UIFont) -> Picture {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: UIColor.white,
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let size = CGSize(
            width: ceil(textSize.width + padding.width * 2),
            height: ceil(textSize.height + padding.height * 2))
        return draw(size) {
            let shape = UIBezierPath(
                roundedRect: CGRect(origin: .zero, size: size).insetBy(
                    dx: bandEdgeWidth / 2, dy: bandEdgeWidth / 2),
                cornerRadius: size.height / 2)
            band.setFill()
            shape.fill()
            bandEdge.setStroke()
            shape.lineWidth = bandEdgeWidth
            shape.stroke()
            (text as NSString).draw(
                at: CGPoint(x: padding.width, y: padding.height), withAttributes: attributes)
        }
    }

    private static func draw(_ size: CGSize, _ drawing: () -> Void) -> Picture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in drawing() }
        return Picture(png: image.pngData() ?? Data(), size: size)
    }
}
