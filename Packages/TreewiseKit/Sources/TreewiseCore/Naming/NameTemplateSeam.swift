import Foundation

/// No text twice in a row between two fields (ADR 0165).
extension NameTemplate {
    /// `next` without the whole words at its start that repeat the end of `previous`, the
    /// longest such run, ignoring case and accents, and without the spaces and punctuation
    /// that then lead it; `next` as it is when it repeats nothing. Empty when it repeats all.
    static func withoutRepeat(of previous: String, in next: String) -> String {
        let words = wordRanges(in: next)
        guard let first = words.first else { return next }
        for last in words.reversed() {
            let start = next[first.lowerBound..<last.upperBound]
            if ends(previous, with: String(start)) {
                return String(next[last.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            }
        }
        return next
    }

    /// Whether `text` ends with `end` as whole words, ignoring case and accents.
    private static func ends(_ text: String, with end: String) -> Bool {
        guard
            let found = text.range(
                of: end, options: [.caseInsensitive, .diacriticInsensitive, .anchored, .backwards])
        else { return false }
        guard found.lowerBound > text.startIndex else { return true }
        let before = text[text.index(before: found.lowerBound)]
        return !(before.isLetter || before.isNumber)
    }

    /// The ranges of the words in `text`: runs of letters and digits.
    private static func wordRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start: String.Index?
        for index in text.indices {
            let isWord = text[index].isLetter || text[index].isNumber
            if isWord, start == nil { start = index }
            if !isWord, let begun = start {
                ranges.append(begun..<index)
                start = nil
            }
        }
        if let begun = start { ranges.append(begun..<text.endIndex) }
        return ranges
    }
}
