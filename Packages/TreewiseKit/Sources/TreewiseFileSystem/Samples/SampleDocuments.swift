import CoreGraphics
import CoreText
import Foundation
import PDFKit

/// Writes what a sample file holds (ADR 0178), by its kind: a photo, a PDF, rich text, a
/// table or plain text, each small and whole, so it opens wherever such a file opens.
struct SampleDocuments {
    /// A PDF's page, A4 in points.
    private static let page = CGSize(width: 595, height: 842)
    private static let margin: CGFloat = 72
    private static let titleSize: CGFloat = 24
    private static let textSize: CGFloat = 12
    private static let lineHeight: CGFloat = 22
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
    /// - Throws: `CocoaError(.fileWriteUnknown)` when a PDF cannot be made.
    func data(for entry: SampleTree.Entry, at url: URL, now: Date) throws -> Data {
        let title = url.deletingPathExtension().lastPathComponent
        let note = Self.note.text(in: language)
        switch url.pathExtension {
        case "jpg":
            return SamplePhoto.jpeg(named: url.lastPathComponent, captured: entry.captured)
        case "pdf":
            let written = entry.captured.flatMap(Self.moment) ?? now - entry.age
            let lines = entry.isForSamplesOnly ? invoiceLines(of: entry, title: title) : [note]
            return try pdf(title: title, lines: lines, written: written)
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

    /// A one-page PDF of real text, with `written` as the date it was made.
    private func pdf(title: String, lines: [String], written: Date) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: Self.page)
        guard let consumer = CGDataConsumer(data: data),
            let context = CGContext(consumer: consumer, mediaBox: &box, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        context.beginPDFPage(nil)
        var baseline = Self.page.height - Self.margin - Self.titleSize
        Self.draw(title, size: Self.titleSize, at: baseline, on: context)
        baseline -= Self.lineHeight
        for line in lines {
            baseline -= Self.lineHeight
            Self.draw(line, size: Self.textSize, at: baseline, on: context)
        }
        context.endPDFPage()
        context.closePDF()
        guard let document = PDFDocument(data: data as Data) else {
            throw CocoaError(.fileWriteUnknown)
        }
        document.documentAttributes = [
            PDFDocumentAttribute.titleAttribute: title,
            PDFDocumentAttribute.creationDateAttribute: written,
            PDFDocumentAttribute.modificationDateAttribute: written,
        ]
        guard let dated = document.dataRepresentation() else {
            throw CocoaError(.fileWriteUnknown)
        }
        return dated
    }

    private static func draw(
        _ text: String, size: CGFloat, at baseline: CGFloat, on context: CGContext
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributed = CFAttributedStringCreate(
            nil, text as CFString, [kCTFontAttributeName: font] as CFDictionary)
        guard let attributed else { return }
        context.textPosition = CGPoint(x: margin, y: baseline)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
    }
}
