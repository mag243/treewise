import CoreGraphics
import CoreText
import Foundation

/// Made-up letters for the UI review, of six kinds that each give their sender another
/// way (ADR 0159, ADR 0163): in a legal form, as an authority, in a sender line, only in a
/// mail domain with a logo that names it whole, only in a logo, or not at all. Each name
/// fits `{date:yyyy.MM.dd} {sender} {text}`.
enum UIReviewLetters {
    /// One kind of letter: what its logo and its text say, and its name without the date
    /// and number.
    struct Kind {
        let logo: [String]
        let text: [String]
        let name: String
    }

    static let kinds = [
        Kind(logo: [], text: ["Kleine Bakker B.V.", "Factuur"], name: "Kleine Bakker Factuur"),
        Kind(
            logo: [], text: ["Belastingdienst", "Aanslag inkomstenbelasting"],
            name: "Belastingdienst Aanslag"),
        Kind(
            logo: [],
            text: ["Retouradres: Groene Advies B.V., Postbus 1, 1234 AB Dorp", "Offerte"],
            name: "Groene Advies Offerte"),
        Kind(
            logo: ["GEMEENTE", "BROEKHOVEN"], text: ["Advies duurzaamheid", "info@broekhoven.nl"],
            name: "Gemeente Broekhoven Advies duurzaamheid"),
        Kind(
            logo: ["NATUUR EN CO B.V."], text: ["Rapport", "Bevindingen"],
            name: "Natuur en Co Rapport"),
        Kind(logo: [], text: ["Notities", "Losse gedachten"], name: "Notities"),
    ]

    private static let daysInMonth = 28
    private static let pageSize = CGSize(width: 595, height: 842)
    private static let fontSize: CGFloat = 14
    private static let logoFontSize: CGFloat = 36
    private static let lineGap: CGFloat = 8
    private static let margin: CGFloat = 40

    /// Writes `count` letters into `folder`, the kinds in turn, each dated a day later.
    static func write(_ count: Int, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 1...count {
            let kind = kinds[(number - 1) % kinds.count]
            let month = 1 + (number - 1) / daysInMonth
            let day = 1 + (number - 1) % daysInMonth
            let date = String(format: "2026.%02d.%02d", month, day)
            try write(
                kind, dated: String(format: "Datum: %d-%d-2026", day, month),
                to: folder.appendingPathComponent("\(date) \(kind.name) \(number).pdf"))
        }
    }

    /// Writes one letter of `kind` to `url`, with `date` as a line of its text.
    static func write(_ kind: Kind, dated date: String, to url: URL) throws {
        var box = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.beginPDFPage(nil)
        var top = pageSize.height
        if !kind.logo.isEmpty {
            let size = CGSize(width: pageSize.width, height: pageSize.height / 4)
            top -= size.height
            context.draw(
                try picture(of: kind.logo, size: size),
                in: CGRect(origin: CGPoint(x: 0, y: top), size: size))
        }
        draw(kind.text + [date], in: context, top: top, fontSize: fontSize)
        context.endPDFPage()
        context.closePDF()
    }

    /// A logo: the lines drawn as a picture, so the page's text does not hold them.
    private static func picture(of lines: [String], size: CGSize) throws -> CGImage {
        guard
            let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        draw(lines, in: context, top: size.height, fontSize: logoFontSize)
        guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return image
    }

    private static func draw(
        _ lines: [String], in context: CGContext, top: CGFloat, fontSize: CGFloat
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        for (index, line) in lines.enumerated() {
            let text = NSAttributedString(
                string: line,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):
                        CGColor(gray: 0, alpha: 1),
                ])
            context.textPosition = CGPoint(
                x: margin, y: top - margin - (fontSize + lineGap) * CGFloat(index + 1))
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
    }
}
