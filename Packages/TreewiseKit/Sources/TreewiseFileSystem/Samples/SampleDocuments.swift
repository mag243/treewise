import Foundation

/// Writes what a sample file holds (ADR 0178), by its kind: a photo, a PDF, rich text, a
/// table or plain text, each small and whole, so it opens wherever such a file opens.
struct SampleDocuments {
    /// The months a table lists, and the amounts its rows start at and differ by.
    private static let months = 12
    static let leastAmount = 40
    static let amountSpread = 160
    /// The parts of a written date, `yyyy:MM:dd HH:mm:ss`.
    private static let dateParts = 6

    static let note = SampleTree.Name(
        en: "A sample file made by Treewise. Rename it, move it or delete it as you like.",
        nl: "Een voorbeeldbestand, gemaakt door Treewise. Hernoem, verplaats of verwijder het "
            + "zoals je wilt.",
        de: "Eine Beispieldatei, von Treewise erstellt. Benenne sie um, verschiebe oder lösche "
            + "sie, wie du möchtest.")

    private static let month = SampleTree.Name(en: "Month", nl: "Maand", de: "Monat")

    let language: String

    /// What the file of `entry` at `url` holds, made at `now`.
    func data(for entry: SampleTree.Entry, at url: URL, now: Date) -> Data {
        let title = url.deletingPathExtension().lastPathComponent
        let key = ((entry.path.last?.en ?? "") as NSString).deletingPathExtension
        let note = Self.note.text(in: language)
        let lines = (SampleTree.texts[key] ?? []).map { sentences in
            sentences.map { $0.text(in: language) }.joined(separator: " ")
        }
        switch url.pathExtension {
        case "jpg":
            return SamplePhoto.jpeg(named: url.lastPathComponent, captured: entry.captured)
        case "pdf":
            let written = entry.captured.flatMap(Self.moment) ?? now - entry.age
            return SamplePage.pdf(
                of: pages(for: entry, key: key, title: title), written: written)
        case "rtf":
            return Data(richText(title: title, paragraphs: lines, note: note).utf8)
        case "csv":
            return Data(table(seed: Self.seed(of: title)).utf8)
        case "md":
            let items = lines.map { "- \($0)" }.joined(separator: "\n")
            return Data("# \(title)\n\n\(items)\n\n_\(note)_\n".utf8)
        default:
            let body = lines.joined(separator: "\n")
            return Data("\(title)\n\n\(body)\n\n\(note)\n".utf8)
        }
    }

    /// A text with its title in bold, a paragraph to a line of the file, and the note
    /// small at its end.
    private func richText(title: String, paragraphs: [String], note: String) -> String {
        let body = paragraphs.map { "\(Self.rtf($0))\\par\\par\n" }.joined()
        return "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\f0\\fs36\\b "
            + "\(Self.rtf(title))\\b0\\par\\par\n\\fs24 \(body)"
            + "{\\fs18\\i \(Self.rtf(note))}\\par\n}\n"
    }

    /// A number from `text`, the same every time, to vary what the files hold.
    static func seed(of text: String) -> Int {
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

    /// A year's amounts by month.
    private func table(seed: Int) -> String {
        let rows = (1...Self.months).map { month in
            let sum = Self.leastAmount + (seed &* month) % Self.amountSpread
            return "2026-\(month < 10 ? "0" : "")\(month),\(sum)"
        }
        let heading = "\(Self.month.text(in: language)),\(SampleTree.amount.text(in: language))"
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
}
