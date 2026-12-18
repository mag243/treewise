import CoreGraphics
import Foundation

/// One page of a sample PDF (ADR 0178), described from its top left in points: text in
/// Helvetica, lines, rectangles and discs. The file is written out here, object by object,
/// so the date inside it is the one given on every system.
struct SamplePage {
    /// The page's two fonts, by their names in the file.
    enum Font: String {
        case regular = "F1"
        case bold = "F2"

        /// The part of a letter's size its width comes to on average, to estimate how wide
        /// a text is.
        var letterWidth: Double { self == .bold ? 0.56 : 0.5 }
    }

    /// A color in parts of red, green and blue.
    struct Color {
        let red: Double
        let green: Double
        let blue: Double

        static let ink = Color(red: 0.13, green: 0.14, blue: 0.16)
        static let grey = Color(red: 0.42, green: 0.44, blue: 0.47)
        static let rule = Color(red: 0.8, green: 0.81, blue: 0.83)
        static let band = Color(red: 0.94, green: 0.95, blue: 0.96)
        static let white = Color(red: 1, green: 1, blue: 1)
        static let accent = Color(red: 0.1, green: 0.38, blue: 0.6)

        fileprivate var parts: String { String(format: "%.3f %.3f %.3f", red, green, blue) }
    }

    /// A4 upright, and on its side as a slide, in points.
    static let upright = CGSize(width: 595, height: 842)
    static let slide = CGSize(width: 842, height: 595)
    /// The part of a letter's size a wrapped line counts for each letter: wider than the
    /// average, so a line of wide letters stays inside its width too.
    private static let wrapWidth = 0.56
    /// A line's height in parts of its letters' size.
    private static let leading = 1.45
    /// How far a curve's handles lie from its ends for a quarter of a circle.
    private static let roundness = 0.5523
    /// The digits of an object's place in the file's table.
    private static let offsetDigits = 10
    private static let octal = 8
    private static let secondsInMinute = 60
    private static let minutesInHour = 60

    let size: CGSize
    private var content = ""

    init(size: CGSize = SamplePage.upright) {
        self.size = size
    }

    // MARK: - Drawing

    /// Writes `text` with its baseline's start at `x`, `y`.
    mutating func text(
        _ text: String, x: Double, y: Double, size: Double, font: Font = .regular,
        color: Color = .ink
    ) {
        content +=
            "BT /\(font.rawValue) \(Self.number(size)) Tf \(color.parts) rg 1 0 0 1 "
            + "\(Self.number(x)) \(Self.number(flipped(y))) Tm (\(Self.escaped(text))) Tj ET\n"
    }

    /// Writes `text` with the middle of its baseline at about `x`, `y`.
    mutating func centered(
        _ text: String, x: Double, y: Double, size: Double, font: Font = .regular,
        color: Color = .ink
    ) {
        let width = Double(text.count) * size * font.letterWidth
        self.text(text, x: x - width / 2, y: y, size: size, font: font, color: color)
    }

    /// Writes `text` from `x`, `y` in lines at most `width` wide, and returns the baseline
    /// of the line after the last.
    mutating func paragraph(
        _ text: String, x: Double, y: Double, width: Double, size: Double, color: Color = .ink
    ) -> Double {
        let most = max(Int(width / (size * Self.wrapWidth)), 1)
        var lines: [String] = []
        var line = ""
        for word in text.split(separator: " ") {
            if !line.isEmpty, line.count + word.count + 1 > most {
                lines.append(line)
                line = ""
            }
            line += line.isEmpty ? String(word) : " \(word)"
        }
        lines.append(line)
        for (index, line) in lines.enumerated() {
            self.text(
                line, x: x, y: y + Double(index) * size * Self.leading, size: size, color: color)
        }
        return y + Double(lines.count) * size * Self.leading
    }

    /// Fills `rect` with `color`.
    mutating func fill(_ rect: CGRect, _ color: Color) {
        content += "\(color.parts) rg \(box(rect)) re f\n"
    }

    /// Draws the edge of `rect`.
    mutating func stroke(_ rect: CGRect, _ color: Color, width: Double) {
        content += "\(color.parts) RG \(Self.number(width)) w \(box(rect)) re S\n"
    }

    /// Draws a line from `start` to `end`.
    mutating func line(from start: CGPoint, to end: CGPoint, _ color: Color, width: Double) {
        content +=
            "\(color.parts) RG \(Self.number(width)) w \(point(start)) m \(point(end)) l S\n"
    }

    /// Fills a disc around `center`.
    mutating func disc(center: CGPoint, radius: Double, _ color: Color) {
        let reach = radius * Self.roundness
        let (x, y) = (center.x, center.y)
        func curve(_ first: CGPoint, _ second: CGPoint, _ end: CGPoint) -> String {
            "\(point(first)) \(point(second)) \(point(end)) c "
        }
        content +=
            "\(color.parts) rg \(point(CGPoint(x: x + radius, y: y))) m "
            + curve(
                CGPoint(x: x + radius, y: y + reach), CGPoint(x: x + reach, y: y + radius),
                CGPoint(x: x, y: y + radius))
            + curve(
                CGPoint(x: x - reach, y: y + radius), CGPoint(x: x - radius, y: y + reach),
                CGPoint(x: x - radius, y: y))
            + curve(
                CGPoint(x: x - radius, y: y - reach), CGPoint(x: x - reach, y: y - radius),
                CGPoint(x: x, y: y - radius))
            + curve(
                CGPoint(x: x + reach, y: y - radius), CGPoint(x: x + radius, y: y - reach),
                CGPoint(x: x + radius, y: y))
            + "f\n"
    }

    /// A PDF counts from the page's foot.
    private func flipped(_ y: Double) -> Double { size.height - y }

    private func point(_ point: CGPoint) -> String {
        "\(Self.number(point.x)) \(Self.number(flipped(point.y)))"
    }

    private func box(_ rect: CGRect) -> String {
        "\(Self.number(rect.minX)) \(Self.number(flipped(rect.maxY))) "
            + "\(Self.number(rect.width)) \(Self.number(rect.height))"
    }

    private static func number(_ value: Double) -> String { String(format: "%.2f", value) }

    // MARK: - The file

    /// The page as a PDF file, with `written` as the date it was made.
    func pdf(written: Date) -> Data {
        Self.pdf(of: [self], written: written)
    }

    /// `pages` as one PDF file, with `written` as the date it was made.
    static func pdf(of pages: [SamplePage], written: Date) -> Data {
        let date = Self.date(written)
        let font = "<< /Type /Font /Subtype /Type1 /Encoding /WinAnsiEncoding /BaseFont"
        // The catalog, the list of pages and the two fonts come first; then each page
        // with its content.
        let first = 5
        let kids = pages.indices.map { "\(first + 2 * $0) 0 R" }.joined(separator: " ")
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [\(kids)] /Count \(pages.count) >>",
            "\(font) /Helvetica >>",
            "\(font) /Helvetica-Bold >>",
        ]
        for (index, page) in pages.enumerated() {
            objects.append(
                "<< /Type /Page /Parent 2 0 R "
                    + "/MediaBox [0 0 \(Int(page.size.width)) \(Int(page.size.height))] "
                    + "/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> "
                    + "/Contents \(first + 2 * index + 1) 0 R >>")
            objects.append(
                "<< /Length \(page.content.utf8.count) >>\nstream\n\(page.content)endstream")
        }
        objects.append("<< /Producer (Treewise) /CreationDate (\(date)) /ModDate (\(date)) >>")
        // Every character written is ASCII, so a text's length is its length in the file.
        var file = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(file.utf8.count)
            file += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let table = file.utf8.count
        file += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for offset in offsets {
            let digits = String(offset)
            file +=
                String(repeating: "0", count: Self.offsetDigits - digits.count) + digits
                + " 00000 n \n"
        }
        file +=
            "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R /Info \(objects.count) 0 R >>\n"
            + "startxref\n\(table)\n%%EOF\n"
        return Data(file.utf8)
    }

    /// `text` as a PDF writes it between brackets, in the letters of Western Europe: its
    /// own marks escaped, and every character outside ASCII by its number.
    private static func escaped(_ text: String) -> String {
        let bytes = text.data(using: .windowsCP1252, allowLossyConversion: true) ?? Data()
        return bytes.map { byte in
            switch byte {
            case UInt8(ascii: "("), UInt8(ascii: ")"), UInt8(ascii: "\\"):
                "\\" + String(UnicodeScalar(byte))
            case UInt8(ascii: " ")...UInt8(ascii: "~"):
                String(UnicodeScalar(byte))
            default:
                "\\" + String(byte, radix: octal)
            }
        }.joined()
    }

    /// `date` as a PDF writes it, in the device's time, with how far that is from UTC.
    private static func date(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)
        let seconds = TimeZone.current.secondsFromGMT(for: date)
        let minutes = abs(seconds) / secondsInMinute
        return String(
            format: "D:%04d%02d%02d%02d%02d%02d%@%02d'%02d'", parts.year ?? 0, parts.month ?? 0,
            parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0,
            seconds < 0 ? "-" : "+", minutes / minutesInHour, minutes % minutesInHour)
    }
}
