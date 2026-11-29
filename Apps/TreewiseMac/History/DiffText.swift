import AppKit
import TreewiseCore

/// A diff as text, one above the other as `git diff` writes it (ADR 0153): a heading for
/// each file, a line for each part's `@@` heading, and each line with its numbers before
/// and after, its mark, and its colour across the width.
@MainActor
enum DiffText {
    private static let fontSize = NSFont.smallSystemFontSize
    private static let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    private static let headingFont = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
    /// How strong a line's colour is behind its text, so the text stays readable.
    private static let tint: CGFloat = 0.16

    static func make(_ diff: GitDiff) -> NSAttributedString {
        let text = NSMutableAttributedString()
        let width = numberWidth(diff)
        for (index, file) in diff.files.enumerated() {
            // A blank line between files, outside the next heading's colour.
            if index > 0 { append("", to: text) }
            append(heading(file), to: text, font: headingFont, fill: .tertiarySystemFill)
            appendBody(of: file, width: width, to: text)
        }
        return text
    }

    private static func appendBody(
        of file: GitFileDiff, width: Int, to text: NSMutableAttributedString
    ) {
        if file.isBinary {
            append(binary(file), to: text, color: .secondaryLabelColor)
            return
        }
        if file.hunks.isEmpty, case .renamed(let old) = file.change {
            append(
                String(localized: "Renamed from \(old)"), to: text, color: .secondaryLabelColor)
            return
        }
        for hunk in file.hunks {
            let heading = "@@ -\(hunk.oldStart) +\(hunk.newStart) @@ \(hunk.section)"
            append(heading, to: text, color: .secondaryLabelColor, fill: .secondarySystemFill)
            for line in hunk.lines { append(line, width: width, to: text) }
        }
    }

    /// A binary file's line, with its sizes before and after as far as they are known.
    private static func binary(_ file: GitFileDiff) -> String {
        let size = { (bytes: Int64) in
            ItemSizeFormatter.bytes(bytes, locale: .autoupdatingCurrent)
        }
        let old = file.oldSize.map(size)
        let new = file.newSize.map(size)
        switch file.change {
        case .added:
            if let new { return String(localized: "Binary file added: \(new)") }
        case .deleted:
            if let old { return String(localized: "Binary file deleted: \(old)") }
        case .modified, .renamed:
            if let old, let new { return String(localized: "Binary file changed: \(old) → \(new)") }
        }
        return String(localized: "Binary file changed")
    }

    private static func heading(_ file: GitFileDiff) -> String {
        switch file.change {
        case .renamed(let old): "\(old) → \(file.path)"
        case .added, .deleted, .modified: file.path
        }
    }

    private static func append(
        _ line: GitDiffHunk.Line, width: Int, to text: NSMutableAttributedString
    ) {
        let old = line.oldNumber.map(String.init) ?? ""
        let new = line.newNumber.map(String.init) ?? ""
        let mark: String
        let fill: NSColor?
        switch line.kind {
        case .context: (mark, fill) = (" ", nil)
        case .added: (mark, fill) = ("+", NSColor.systemGreen.withAlphaComponent(tint))
        case .removed: (mark, fill) = ("-", NSColor.systemRed.withAlphaComponent(tint))
        }
        let numbers = pad(old, width) + " " + pad(new, width) + " "
        let row = NSMutableAttributedString(
            string: numbers,
            attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor])
        row.append(
            NSAttributedString(
                string: mark + " " + line.text + "\n",
                attributes: [.font: font, .foregroundColor: NSColor.labelColor]))
        if let fill {
            row.addAttribute(
                .diffLineBackground, value: fill, range: NSRange(location: 0, length: row.length))
        }
        text.append(row)
    }

    private static func append(
        _ string: String, to text: NSMutableAttributedString, font: NSFont = font,
        color: NSColor = .labelColor, fill: NSColor? = nil
    ) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if let fill { attributes[.diffLineBackground] = fill }
        text.append(NSAttributedString(string: string + "\n", attributes: attributes))
    }

    /// The digits of the highest line number, so the numbers line up.
    private static func numberWidth(_ diff: GitDiff) -> Int {
        let highest =
            diff.files.flatMap(\.hunks).flatMap(\.lines)
            .map { max($0.oldNumber ?? 0, $0.newNumber ?? 0) }.max() ?? 0
        return String(highest).count
    }

    private static func pad(_ number: String, _ width: Int) -> String {
        String(repeating: " ", count: max(0, width - number.count)) + number
    }
}
