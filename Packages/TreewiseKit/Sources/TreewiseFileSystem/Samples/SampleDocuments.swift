import Foundation

/// Writes what a sample file holds (ADR 0178), by its kind: a photo, a PDF, rich text, a
/// table or plain text, each small and whole, so it opens wherever such a file opens.
struct SampleDocuments {
    /// A PDF's page, A4 in points, and where its text is set.
    private static let pageWidth = 595
    private static let pageHeight = 842
    private static let margin = 72
    private static let titleSize = 24
    private static let textSize = 12
    private static let lineHeight = 22
    /// The digits of an object's place in a PDF's table.
    private static let offsetDigits = 10
    private static let octal = 8
    private static let secondsInMinute = 60
    private static let minutesInHour = 60
    /// The months a table lists, and the amounts its rows start at and differ by.
    private static let months = 12
    private static let leastAmount = 40
    private static let amountSpread = 160
    /// The parts of a written date, `yyyy:MM:dd HH:mm:ss`.
    private static let dateParts = 6

    private static let note = SampleTree.Name(
        en: "A sample file made by Treewise. Rename it, move it or delete it as you like.",
        nl: "Een voorbeeldbestand, gemaakt door Treewise. Hernoem, verplaats of verwijder het "
            + "zoals je wilt.",
        de: "Eine Beispieldatei, von Treewise erstellt. Benenne sie um, verschiebe oder lösche "
            + "sie, wie du möchtest.")
    private static let invoice = SampleTree.Name(en: "Invoice", nl: "Factuur", de: "Rechnung")
    private static let date = SampleTree.Name(en: "Date", nl: "Datum", de: "Datum")
    private static let total = SampleTree.Name(en: "Total", nl: "Totaal", de: "Summe")
    private static let month = SampleTree.Name(en: "Month", nl: "Maand", de: "Monat")
    private static let amount = SampleTree.Name(en: "Amount", nl: "Bedrag", de: "Betrag")

    let language: String

    /// What the file of `entry` at `url` holds, made at `now`.
    ///
    func data(for entry: SampleTree.Entry, at url: URL, now: Date) -> Data {
        let title = url.deletingPathExtension().lastPathComponent
        let note = Self.note.text(in: language)
        switch url.pathExtension {
        case "jpg":
            return SamplePhoto.jpeg(named: url.lastPathComponent, captured: entry.captured)
        case "pdf":
            let written = entry.captured.flatMap(Self.moment) ?? now - entry.age
            let lines = entry.isForSamplesOnly ? invoiceLines(of: entry, title: title) : [note]
            return pdf(title: title, lines: lines, written: written)
        case "rtf":
            return Data(
                "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\f0\\fs36\\b \(Self.rtf(title))\\b0\\par\\par\\fs24 \(Self.rtf(note))\\par}\n"
                    .utf8)
        case "csv":
            return Data(table(seed: Self.seed(of: title)).utf8)
        case "md":
            return Data("# \(title)\n\n\(note)\n".utf8)
        default:
            return Data("\(title)\n\n\(note)\n".utf8)
        }
    }

    /// A number from `text`, the same every time, to vary what the files hold.
    private static func seed(of text: String) -> Int {
        text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
    }

    /// The moment written as `yyyy:MM:dd HH:mm:ss`, in the device's calendar, which is the
    /// one a name's date is read in.
    private static func moment(_ written: String) -> Date? {
        let parts = written.components(separatedBy: CharacterSet(charactersIn: ": "))
            .compactMap { Int($0) }
        guard parts.count == dateParts else { return nil }
        return Calendar.current.date(
            from: DateComponents(
                year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4],
                second: parts[5]))
    }

    /// An invoice's lines: what it is, the day it was written and what it comes to.
    private func invoiceLines(of entry: SampleTree.Entry, title: String) -> [String] {
        let day = (entry.captured ?? "").prefix(while: { $0 != " " })
            .replacingOccurrences(of: ":", with: "-")
        let sum = Self.leastAmount + Self.seed(of: title) % Self.amountSpread
        return [
            Self.invoice.text(in: language),
            "\(Self.date.text(in: language)): \(day)",
            "\(Self.total.text(in: language)): \(sum).50",
        ]
    }

    /// A year's amounts by month.
    private func table(seed: Int) -> String {
        let rows = (1...Self.months).map { month in
            let sum = Self.leastAmount + (seed &* month) % Self.amountSpread
            return "2026-\(month < 10 ? "0" : "")\(month),\(sum)"
        }
        let heading = "\(Self.month.text(in: language)),\(Self.amount.text(in: language))"
        return ([heading] + rows).joined(separator: "\n") + "\n"
    }

    /// `text` as RTF writes it: its own marks escaped, and every character outside ASCII
    /// by its number.
    private static func rtf(_ text: String) -> String {
        text.unicodeScalars.map { scalar in
            switch scalar {
            case "\\", "{", "}": "\\\(scalar)"
            case _ where scalar.isASCII: String(scalar)
            default: "\\u\(Int16(truncatingIfNeeded: scalar.value))?"
            }
        }.joined()
    }

    /// A one-page PDF of real text, with `written` as the date it was made: written out
    /// here, object by object, so the date inside it is the one given on every system.
    private func pdf(title: String, lines: [String], written: Date) -> Data {
        var content = "BT\n/F1 \(Self.titleSize) Tf\n"
        content += "\(Self.margin) \(Self.pageHeight - Self.margin - Self.titleSize) Td\n"
        content += "(\(Self.pdfText(title))) Tj\n/F1 \(Self.textSize) Tf\n"
        for (index, line) in lines.enumerated() {
            let step = index == 0 ? 2 * Self.lineHeight : Self.lineHeight
            content += "0 -\(step) Td\n(\(Self.pdfText(line))) Tj\n"
        }
        content += "ET\n"
        let date = Self.pdfDate(written)
        let page =
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(Self.pageWidth) \(Self.pageHeight)] "
            + "/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>"
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            page,
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
            "<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream",
            "<< /Producer (Treewise) /CreationDate (\(date)) /ModDate (\(date)) >>",
        ]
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
    private static func pdfText(_ text: String) -> String {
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
    private static func pdfDate(_ date: Date) -> String {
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
