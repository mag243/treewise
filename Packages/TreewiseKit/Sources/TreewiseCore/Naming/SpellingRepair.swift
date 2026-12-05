import Foundation

/// A name that fits its pattern while the part its sender takes is the document's sender
/// with a typo, spelled as the document spells it (ADR 0169): `Ab Lumun Advies` becomes
/// `Ab Lumen Advies`. A document may be misread too, so a repair is only ever a proposal.
public enum SpellingRepair {
    /// The fields whose part a document's value may repair.
    static let repairedFields: Set<String> = ["sender"]

    /// `name` with the part of each repaired field spelled as `values` spell it, keeping its
    /// extension and the name's case, or nil when no part has a typo or the repaired name
    /// would not fit. Spaces, hyphens and case alone are no typo, nor is a part that is only
    /// the value's start.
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
            guard compact(part) != compact(value),
                NearlySameText.isTypo(part.lowercased(), of: value.lowercased())
            else { continue }
            repaired.replaceSubrange(mark.range, with: cased(value, like: part))
        }
        guard repaired != stem, template.matches(repaired, fixed: fixed) else { return nil }
        return repaired + pathExtension
    }

    /// What remembers that the user skipped the repair of `name` to `repaired`, so it is not
    /// offered again for that spelling.
    public static func declineKey(name: String, repaired: String) -> String {
        "\(name)\n\(repaired)"
    }

    /// `value` written in the case of `part`, word by word where both have as many words.
    static func cased(_ value: String, like part: String) -> String {
        let written = value.split(separator: " ", omittingEmptySubsequences: false)
        let words = part.split(separator: " ", omittingEmptySubsequences: false)
        guard written.count == words.count else { return value }
        return zip(written, words).map { word, like in
            let (word, like) = (String(word), String(like))
            if like == like.uppercased(), like != like.lowercased() { return word.uppercased() }
            if like == like.lowercased(), like != like.uppercased() { return word.lowercased() }
            if word == word.uppercased() { return word.prefix(1) + word.dropFirst().lowercased() }
            return word
        }.joined(separator: " ")
    }

    /// `text` in lower case with only its letters and digits.
    private static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
