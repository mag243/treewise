import Foundation

/// A name that fits its pattern while the part its sender takes is the document's sender
/// with a typo, spelled as the document spells it (ADR 0169): `Ab Lumun Advies` becomes
/// `Ab Lumen Advies`. A document may be misread too, so a repair is only ever a proposal.
public enum SpellingRepair {
    /// The fields whose part a document's value may repair.
    static let repairedFields: Set<String> = ["sender"]

    /// `name` with the part of each repaired field spelled as `values` spell it, or nil when
    /// no part has a typo or the repaired name would not fit. The words at the part's start
    /// that are nearly the value, written without spaces, are repaired word by word where
    /// the value has as many words, else letter by letter where it has as many letters,
    /// keeping the name's case; a value in another form with letters added or left out
    /// repairs nothing, as a misread logo may give it. Spaces, hyphens and case alone are no
    /// typo, nor is a part that is only the value's start.
    public static func repairing(
        _ name: String, kind: ItemKind, template: NameTemplate, fixed: [String: String],
        values: [String: NameTemplate.Value]
    ) -> String? {
        let (stem, pathExtension) = FileName.split(name, kind: kind)
        var repaired = stem
        // From the end, so the ranges before stay where they are.
        let marks = template.fieldMarks(in: stem, fixed: fixed).sorted {
            $0.range.lowerBound > $1.range.lowerBound
        }
        for mark in marks where repairedFields.contains(mark.key) {
            guard case .text(let value) = values[mark.key] else { continue }
            let part = String(stem[mark.range])
            guard let fixed = repairing(part, as: value) else { continue }
            repaired.replaceSubrange(mark.range, with: fixed)
        }
        guard repaired != stem, template.matches(repaired, fixed: fixed) else { return nil }
        return repaired + pathExtension
    }

    /// What remembers that the user skipped the repair of `name` to `repaired`, so it is not
    /// offered again for that spelling.
    public static func declineKey(name: String, repaired: String) -> String {
        "\(name)\n\(repaired)"
    }

    /// `part` with its first words spelled as `value`, the most words first, or nil when no
    /// start of it is `value` with a typo.
    static func repairing(_ part: String, as value: String) -> String? {
        let read = compact(value)
        let valueWords = value.split(separator: " ").map(String.init)
        let words = part.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        for count in stride(from: words.count, through: 1, by: -1) {
            let start = Array(words.prefix(count))
            let written = compact(start.joined(separator: " "))
            guard written != read, NearlySameText.isTypo(written, of: read) else { continue }
            let spelled =
                valueWords.count == count
                ? zip(valueWords, start).map { cased($0, like: $1) }.joined(separator: " ")
                : spelled(start.joined(separator: " "), as: read)
            guard let spelled else { continue }
            let rest = words.dropFirst(count).joined(separator: " ")
            return spelled + (rest.isEmpty ? "" : " " + rest)
        }
        return nil
    }

    /// `word` in the case of `like`: all capitals, all small, or a capital first where `word`
    /// is written in one case; else as `word` has it.
    static func cased(_ word: String, like: String) -> String {
        let hasCase = { (text: String) in text.uppercased() != text.lowercased() }
        if hasCase(like), like == like.uppercased() { return word.uppercased() }
        if hasCase(like), like == like.lowercased() { return word.lowercased() }
        let oneCase = word == word.uppercased() || word == word.lowercased()
        if like.first?.isUppercase == true, oneCase {
            return word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }
        return word
    }

    /// `text` with its letters and digits, in order, replaced by those of `letters`, each in
    /// the case of the one it replaces; its other characters stay. Nil where the counts
    /// differ, as a letter whose lower case is written with more characters makes them.
    private static func spelled(_ text: String, as letters: String) -> String? {
        let replaced = text.filter { $0.isLetter || $0.isNumber }
        guard replaced.count == letters.count else { return nil }
        var next = letters.makeIterator()
        var spelled = ""
        for character in text {
            guard character.isLetter || character.isNumber, let letter = next.next() else {
                spelled.append(character)
                continue
            }
            spelled += character.isUppercase ? letter.uppercased() : String(letter)
        }
        return spelled
    }

    /// `text` in lower case with only its letters and digits.
    private static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
