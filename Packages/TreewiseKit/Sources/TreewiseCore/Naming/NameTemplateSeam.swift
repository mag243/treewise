import Foundation

/// No text twice in a row between two fields (ADR 0165).
extension NameTemplate {
    /// The field that holds the rest of a name, which takes over an old name and so repeats
    /// what another field fills without the user choosing that.
    static let restOfNameField = "text"

    /// The last field written while only spaces and punctuation follow it: its name, its
    /// value and the length of the name up to its end.
    struct Seam {
        let field: String
        let value: String
        let end: Int
    }

    /// Whether a repetition between these two fields, side by side, is left out: only next
    /// to the rest of the name. Two other fields that say the same were put there by the user.
    static func isRepeatSeam(_ first: String, _ second: String) -> Bool {
        first == restOfNameField || second == restOfNameField
    }

    /// The rest of a name without what the fields written before it already say: for each
    /// of `earlier` in turn, once, the whole words at its start that are that field's value,
    /// where a mark as ` - ` or the end follows them. After a space alone the words belong
    /// to what follows, as `Acme` in "Acme Watch warranty".
    static func withoutLeading(_ earlier: [String], in rest: String) -> String {
        var rest = rest
        for value in earlier {
            let said = wordRanges(in: value).map { folded(value[$0]) }
            let words = wordRanges(in: rest)
            guard !said.isEmpty, words.count >= said.count,
                words.prefix(said.count).map({ folded(rest[$0]) }) == said
            else { continue }
            let end = words[said.count - 1].upperBound
            let next = words.count > said.count ? words[said.count].lowerBound : rest.endIndex
            guard next == rest.endIndex || rest[end..<next].contains(where: { !$0.isWhitespace })
            else { continue }
            rest = String(rest[end...])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        return rest
    }

    /// `next` without the whole words at its start that repeat the end of `previous`, the
    /// longest such run, ignoring case, accents and what stands between the words, and
    /// without the spaces and punctuation that then lead it; `next` as it is when it repeats
    /// nothing. Empty when it repeats all.
    static func withoutRepeat(of previous: String, in next: String) -> String {
        let words = wordRanges(in: next)
        let said = wordRanges(in: previous).map { folded(previous[$0]) }
        let saying = words.map { folded(next[$0]) }
        for count in stride(from: min(said.count, saying.count), to: 0, by: -1)
        where Array(said.suffix(count)) == Array(saying.prefix(count)) {
            return String(next[words[count - 1].upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        return next
    }

    /// A word as it is compared: without case and accents.
    private static func folded(_ word: Substring) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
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
