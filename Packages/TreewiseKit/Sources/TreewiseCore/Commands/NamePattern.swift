/// A name pattern as in the shell and Finder: `*` any characters, `?` one, the rest as
/// written; it matches the whole name.
enum NamePattern {
    private static let anyCharacters: Character = "*"
    private static let oneCharacter: Character = "?"

    /// Whether `pattern` matches all of `name`; both already in their comparison form.
    static func matches(_ name: [Character], _ pattern: [Character]) -> Bool {
        var nameIndex = 0
        var patternIndex = 0
        // Where the last `*` was, and the name's place it was tried from, to try it longer.
        var star: (pattern: Int, name: Int)?
        while nameIndex < name.count {
            if patternIndex < pattern.count, pattern[patternIndex] == anyCharacters {
                star = (patternIndex, nameIndex)
                patternIndex += 1
            } else if patternIndex < pattern.count,
                pattern[patternIndex] == oneCharacter || pattern[patternIndex] == name[nameIndex]
            {
                patternIndex += 1
                nameIndex += 1
            } else if let tried = star {
                star = (tried.pattern, tried.name + 1)
                patternIndex = tried.pattern + 1
                nameIndex = tried.name + 1
            } else {
                return false
            }
        }
        return pattern[patternIndex...].allSatisfy { $0 == anyCharacters }
    }
}
