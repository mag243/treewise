/// A word of a search with `*` for any text, also none, and `?` for one character.
struct WildcardPattern: Sendable {
    private let pattern: [Character]

    /// The pattern a word writes, or `nil` for a word without wildcards.
    init?(_ word: String) {
        guard word.contains(where: { $0 == "*" || $0 == "?" }) else { return nil }
        pattern = Array(word.lowercased())
    }

    /// Whether the pattern stands for the whole name, or for one whole word of it.
    func matches(name: String) -> Bool {
        let name = name.lowercased()
        return matches(Array(name))
            || name.split(whereSeparator: \.isWhitespace).contains { matches(Array($0)) }
    }

    /// Goes through the text once, coming back to the last `*` where it fits no further.
    private func matches(_ text: [Character]) -> Bool {
        var place = 0
        var next = 0
        var star: (next: Int, place: Int)?
        while place < text.count {
            if next < pattern.count, pattern[next] == "*" {
                star = (next + 1, place)
                next += 1
            } else if next < pattern.count, pattern[next] == "?" || pattern[next] == text[place] {
                next += 1
                place += 1
            } else if let last = star {
                star = (last.next, last.place + 1)
                next = last.next
                place = last.place + 1
            } else {
                return false
            }
        }
        return pattern[next...].allSatisfy { $0 == "*" }
    }
}
