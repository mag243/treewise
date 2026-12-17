import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The picture drawn for a sample photo (ADR 0118): a sunset over the sea with a lighthouse
/// on the beach, drawn without a UI framework so it is the same on the iPad and the Mac.
public enum SamplePhoto {
    /// The size of the picture, in pixels.
    private static let size = CGSize(width: 2400, height: 1600)
    private static let quality: CGFloat = 0.85
    private static let bitsPerComponent = 8
    /// Where the sky ends and the sea begins, and the sea ends and the beach begins, as
    /// parts of the picture's height from its top.
    private static let horizon: CGFloat = 0.62
    private static let shore: CGFloat = 0.84
    private static let bands = 3

    /// The skies a photo may have, each from its top colour to the one at the horizon.
    private static let skies: [(top: CGColor, horizon: CGColor)] = [
        (color(0.35, 0.47, 0.78), color(0.98, 0.72, 0.47)),
        (color(0.29, 0.24, 0.55), color(0.99, 0.62, 0.62)),
        (color(0.16, 0.43, 0.78), color(0.6, 0.8, 0.98)),
    ]

    /// A JPEG of the photo named `name`, the sky's colours chosen from the name, so each
    /// photo differs and is the same every time; with `captured` as the date it was taken
    /// in its EXIF data, `yyyy:MM:dd HH:mm:ss`. Empty when it cannot be drawn.
    public static func jpeg(named name: String, captured: String? = nil) -> Data {
        guard let image = picture(named: name) else { return Data() }
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return Data() }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let captured {
            properties[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifDateTimeOriginal: captured
            ]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : Data()
    }

    private static func picture(named name: String) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height),
                bitsPerComponent: bitsPerComponent, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        // The picture is described from its top left, as it is read.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        let seed = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let sky = skies[seed % skies.count]
        gradient(
            sky.top, sky.horizon, in: CGRect(x: 0, y: 0, width: 1, height: horizon), on: context)
        context.setFillColor(color(1, 0.93, 0.75))
        context.fillEllipse(in: scaled(CGRect(x: 0.66, y: 0.42, width: 0.12, height: 0.18)))
        gradient(
            color(0.2, 0.38, 0.55), color(0.1, 0.22, 0.36),
            in: CGRect(x: 0, y: horizon, width: 1, height: shore - horizon), on: context)
        context.setFillColor(color(0.86, 0.76, 0.58))
        context.fill(scaled(CGRect(x: 0, y: shore, width: 1, height: 1 - shore)))
        lighthouse(on: context)
        return context.makeImage()
    }

    /// A white tower with red bands and a dark lantern, on the beach at the left.
    private static func lighthouse(on context: CGContext) {
        context.setFillColor(color(1, 1, 1))
        context.fill(scaled(CGRect(x: 0.2, y: 0.3, width: 0.05, height: 0.58)))
        context.setFillColor(color(0.8, 0.16, 0.16))
        for band in 0..<bands {
            context.fill(
                scaled(CGRect(x: 0.2, y: 0.38 + CGFloat(band) * 0.16, width: 0.05, height: 0.07)))
        }
        context.setFillColor(color(0.15, 0.15, 0.15))
        context.fill(scaled(CGRect(x: 0.19, y: 0.25, width: 0.07, height: 0.05)))
        context.setFillColor(color(1, 0.9, 0.5))
        context.fill(scaled(CGRect(x: 0.205, y: 0.26, width: 0.04, height: 0.03)))
    }

    private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    /// A rectangle given in parts of the picture's width and height, in pixels.
    private static func scaled(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX * size.width, y: rect.minY * size.height,
            width: rect.width * size.width, height: rect.height * size.height)
    }

    private static func gradient(
        _ top: CGColor, _ bottom: CGColor, in rect: CGRect, on context: CGContext
    ) {
        let area = scaled(rect)
        guard
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: [top, bottom] as CFArray, locations: [0, 1])
        else { return }
        context.saveGState()
        context.clip(to: area)
        context.drawLinearGradient(
            gradient, start: CGPoint(x: 0, y: area.minY), end: CGPoint(x: 0, y: area.maxY),
            options: [])
        context.restoreGState()
    }
}
