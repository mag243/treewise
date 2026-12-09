// Composes the App Store's artwork (ADR 0174): the tree of folders beside the app on an
// iPad and an iPhone, as the product page's header and as the search result, in each
// language of the listing (tools/build.sh appstoreartwork).
//
//   swift tools/appstore/artwork/render.swift <tree.svg> <dark screenshots folder> <output folder>
//
// The screenshots folder holds <device>/<locale>/01-folder.png for ipad and iphone, as
// `tools/build.sh appstorescreenshots --dark` writes them. The PNGs have no alpha channel,
// as App Store Connect wants.

import AppKit
import UniformTypeIdentifiers

/// One image: its size in design points and in pixels, and where its parts stand, in
/// design points from the top left.
struct Layout {
    let name: String
    let size: CGSize
    let pixels: CGSize
    /// The tree's left edge, the top of its crown and its scale.
    let tree: (x: CGFloat, y: CGFloat, scale: CGFloat)
    /// The left and top of each device's bezel and the width of its screen.
    let pad: (x: CGFloat, y: CGFloat, width: CGFloat)
    let phone: (x: CGFloat, y: CGFloat, width: CGFloat)
}

/// The header keeps the crown and both devices between 23% and 80% of its height, the
/// band the App Store shows clear of its navigation; the search result is shown whole.
let layouts = [
    Layout(
        name: "header-3840x1646", size: CGSize(width: 1260, height: 540),
        pixels: CGSize(width: 3840, height: 1646), tree: (215, 111, 0.62),
        pad: (470, 125, 480), phone: (935, 175, 107)),
    Layout(
        name: "search-3840x2560", size: CGSize(width: 720, height: 480),
        pixels: CGSize(width: 3840, height: 2560), tree: (20, 75, 0.75),
        pad: (350, 45, 520), phone: (322, 232, 100)),
]
let locales = ["en-US", "nl-NL", "de-DE"]
let screenshot = "01-folder.png"

/// The website's dark paper, and the bezel and its rim in front of it.
let ground: UInt32 = 0x1E1A15
let bezel: UInt32 = 0x0E0C09
let rim: UInt32 = 0x4A4030
let rimWidth: CGFloat = 1.5

/// A device's shape as parts of its screen's width: the bezel around the screen, the
/// screen's corner radius, and a ring of ground that sets it off from what it covers.
struct Shape {
    let aspect: CGFloat
    let border: CGFloat
    let radius: CGFloat
    let gap: CGFloat
}
let padShape = Shape(aspect: 3 / 4, border: 0.025, radius: 0.02, gap: 0)
let phoneShape = Shape(aspect: 2622 / 1206, border: 0.058, radius: 0.138, gap: 0.036)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("render.swift: \(message)\n".utf8))
    exit(1)
}

func colour(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func image(at url: URL) -> NSImage {
    guard let image = NSImage(contentsOf: url) else { fail("cannot read \(url.path)") }
    return image
}

/// Draws a device: its bezel with `outer` as its frame, and `screen` inside it.
func draw(_ screen: NSImage, as shape: Shape, width: CGFloat, outer: CGRect, in context: CGContext) {
    let border = width * shape.border
    let radius = width * shape.radius
    let gap = width * shape.gap
    if gap > 0 {
        context.setFillColor(colour(ground))
        context.addPath(rounded(outer.insetBy(dx: -gap, dy: -gap), radius + border + gap))
        context.fillPath()
    }
    context.setFillColor(colour(bezel))
    context.addPath(rounded(outer, radius + border))
    context.fillPath()
    context.setStrokeColor(colour(rim))
    context.setLineWidth(rimWidth)
    context.addPath(rounded(outer.insetBy(dx: rimWidth / 2, dy: rimWidth / 2), radius + border))
    context.strokePath()
    let frame = outer.insetBy(dx: border, dy: border)
    context.saveGState()
    context.addPath(rounded(frame, radius))
    context.clip()
    screen.draw(in: frame)
    context.restoreGState()
}

/// The image of `layout` with the given tree and screens.
func compose(_ layout: Layout, tree: NSImage, pad: NSImage, phone: NSImage) -> CGImage {
    guard
        let context = CGContext(
            data: nil, width: Int(layout.pixels.width), height: Int(layout.pixels.height),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { fail("no bitmap context") }
    context.setFillColor(colour(ground))
    context.fill(CGRect(origin: .zero, size: layout.pixels))
    let scale = layout.pixels.width / layout.size.width
    context.scaleBy(x: scale, y: scale)
    context.interpolationQuality = .high
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

    /// A rectangle given from the top left, in the context's coordinates from the bottom left.
    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: layout.size.height - y - height, width: width, height: height)
    }
    func device(_ screen: NSImage, _ shape: Shape, _ place: (x: CGFloat, y: CGFloat, width: CGFloat)) {
        let border = place.width * shape.border
        let outer = rect(
            place.x, place.y, place.width + 2 * border, place.width * shape.aspect + 2 * border)
        draw(screen, as: shape, width: place.width, outer: outer, in: context)
    }
    tree.draw(
        in: rect(
            layout.tree.x, layout.tree.y, tree.size.width * layout.tree.scale,
            tree.size.height * layout.tree.scale))
    device(pad, padShape, layout.pad)
    device(phone, phoneShape, layout.phone)
    guard let result = context.makeImage() else { fail("no image") }
    return result
}

func write(_ image: CGImage, to url: URL) {
    guard
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fail("cannot write \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(url.path)") }
}

let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    fail("usage: render.swift <tree.svg> <dark screenshots folder> <output folder>")
}
let tree = image(at: URL(fileURLWithPath: arguments[1]))
let screenshots = URL(fileURLWithPath: arguments[2])
let output = URL(fileURLWithPath: arguments[3])

for locale in locales {
    let pad = image(at: screenshots.appendingPathComponent("ipad/\(locale)/\(screenshot)"))
    let phone = image(at: screenshots.appendingPathComponent("iphone/\(locale)/\(screenshot)"))
    let folder = output.appendingPathComponent(locale)
    do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    } catch {
        fail("cannot create \(folder.path)")
    }
    for layout in layouts {
        let url = folder.appendingPathComponent(layout.name + ".png")
        write(compose(layout, tree: tree, pad: pad, phone: phone), to: url)
    }
}
