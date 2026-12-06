import Foundation

/// A name that fits its pattern while the part its sender takes is written otherwise than
/// the sender's right spelling, spelled right (ADR 0169, ADR 0171): with a typo
/// (`Ab Lumun Advies` for `Ab Lumen Advies`), in another case or with other punctuation
/// between its words. A legal form is never part of it. A name may write only the start of
/// the sender where the folder writes it so; where the folder mixes the two, the form most
/// of its names use is right. A document may be misread, so a repair is only ever a proposal.
public enum SpellingRepair {
    /// The fields whose part a document's value may repair.
    static let repairedFields: Set<String> = ["sender"]
    /// The fewest letters a start of a sender has to have to stand for it.
    static let shortestStart = 4

    /// `name` with the part of each repaired field spelled right by `spellings`, or nil when
    /// no part is written otherwise or the repaired name would not fit. `forms` are the
    /// parts the folder's names give the field, which say which short form it uses.
    public static func repairing(
        _ name: String, kind: ItemKind, template: NameTemplate, fixed: [String: String],
        spellings: SenderSpellings, forms: [String] = []
    ) -> String? {
        let (stem, pathExtension) = FileName.split(name, kind: kind)
        var repaired = stem
        // From the end, so the ranges before stay where they are.
        let marks = template.fieldMarks(in: stem, fixed: fixed).sorted {
            $0.range.lowerBound > $1.range.lowerBound
        }
        for mark in marks where repairedFields.contains(mark.key) {
            let part = String(stem[mark.range])
            guard let fixed = repairing(part, spellings: spellings, forms: forms) else { continue }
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

    /// `part` with its first words spelled right, the most words first, or nil when they
    /// are right already or name no sender `spellings` knows.
    static func repairing(_ part: String, spellings: SenderSpellings, forms: [String]) -> String? {
        let words = part.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        for count in stride(from: words.count, through: 1, by: -1) {
            var core = Array(words.prefix(count))
            var legal: [String] = []
            while core.count > 1, let last = core.last, SenderSpellings.isLegalForm(last) {
                legal.insert(core.removeLast(), at: 0)
            }
            let written = core.joined(separator: " ")
            let key = SenderSpellings.key(written)
            guard !key.isEmpty else { continue }
            let right: SenderSpellings.Spelling
            let matched: String
            if let found = spellings.spelling(nearly: key) {
                (right, matched) = (found, found.text)
            } else if key.count >= shortestStart, let found = spellings.spelling(startingWith: key)
            {
                (right, matched) = (found, startWords(of: found.text, key: key))
            } else {
                continue
            }
            let target = shortForm(of: right.text, forms: forms) ?? matched
            let reshaped = wordCount(target) != wordCount(matched)
            guard
                let spelled = reshaped
                    ? shortened(written, to: target, saysCase: right.saysCase)
                    : spelled(
                        written, as: target, saysCase: right.saysCase, joins: right.isKept),
                spelled != written
            else { return nil }
            let rest = (legal + words.dropFirst(count)).joined(separator: " ")
            return spelled + (rest.isEmpty ? "" : " " + rest)
        }
        return nil
    }

    /// The words of `spelling` the folder's names use most where they write that sender, a
    /// tie going to the whole; nil when the folder's names do not write it.
    static func shortForm(of spelling: String, forms: [String]) -> String? {
        let words = spelling.split(separator: " ").map(String.init)
        let keys = (1...max(words.count, 1)).map {
            SenderSpellings.key(words.prefix($0).joined(separator: " "))
        }
        var counts: [Int: Int] = [:]
        for form in forms {
            let key = SenderSpellings.key(form)
            if let index = keys.firstIndex(of: key) {
                counts[index + 1, default: 0] += 1
            } else if let whole = keys.last, NearlySameText.isTypo(key, of: whole) {
                counts[words.count, default: 0] += 1
            }
        }
        guard let most = counts.values.max() else { return nil }
        let top = counts.filter { $0.value == most }.map(\.key)
        let chosen = top.count == 1 ? top[0] : words.count
        return words.prefix(chosen).joined(separator: " ")
    }

    /// `written` as the folder's form `target` of its sender, which has other words: as
    /// `target` writes it where that says which letters are capitals, else word by word in
    /// the case of `written`'s.
    private static func shortened(_ written: String, to target: String, saysCase: Bool)
        -> String
    {
        guard !saysCase else { return target }
        let writtenWords = written.split(separator: " ").map(String.init)
        return target.split(separator: " ").enumerated().map { index, word in
            cased(String(word), like: writtenWords[min(index, writtenWords.count - 1)])
        }.joined(separator: " ")
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(separator: " ").count
    }

    /// The words of `spelling` whose key is `key`.
    private static func startWords(of spelling: String, key: String) -> String {
        let words = spelling.split(separator: " ").map(String.init)
        let count = (1...words.count).first {
            SenderSpellings.key(words.prefix($0).joined(separator: " ")) == key
        }
        return words.prefix(count ?? words.count).joined(separator: " ")
    }

    /// `written` spelled as `target`: as `target` writes it where that says which letters
    /// are capitals, else in the case of `written`; letter by letter in `written`'s form where
    /// the two have as many letters but not as many words, as a web address writes a name.
    /// Nil where neither fits, as a form with letters added or left out, and where `target`
    /// writes the same letters in fewer words: it never joins a name's words. A `target`
    /// that `joins`, as only a spelling the user kept does, is written as it is.
    static func spelled(
        _ written: String, as target: String, saysCase: Bool, joins: Bool = false
    ) -> String? {
        if joins { return target }
        let targetWords = target.split(separator: " ").map(String.init)
        let writtenWords = written.split(separator: " ").map(String.init)
        let sameLetters = SenderSpellings.key(written) == SenderSpellings.key(target)
        // A web address or a logo runs the words together, which says nothing of where
        // they break.
        if sameLetters, targetWords.count < writtenWords.count { return nil }
        if saysCase, sameLetters || targetWords.count == writtenWords.count { return target }
        if targetWords.count == writtenWords.count {
            return zip(targetWords, writtenWords).map { cased($0, like: $1) }.joined(
                separator: " ")
        }
        if sameLetters, !saysCase { return lettersCased(target, like: written) }
        return spelled(written, asLetters: SenderSpellings.key(target))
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

    /// `text` with each letter in the case of the letter at its place in `like`.
    private static func lettersCased(_ text: String, like: String) -> String {
        var cases = like.filter(\.isLetter).map(\.isUppercase).makeIterator()
        return String(
            text.map { character -> String in
                guard character.isLetter, let upper = cases.next() else { return String(character) }
                return upper ? character.uppercased() : character.lowercased()
            }.joined())
    }

    /// `text` with its letters and digits, in order, replaced by those of `letters`, each in
    /// the case of the one it replaces; its other characters stay. Nil where the counts
    /// differ, as a letter whose lower case is written with more characters makes them.
    private static func spelled(_ text: String, asLetters letters: String) -> String? {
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
}
