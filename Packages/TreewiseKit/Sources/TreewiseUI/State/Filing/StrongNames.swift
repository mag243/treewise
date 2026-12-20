import Foundation

/// Sets the names in a sentence apart as strong, whatever characters they hold: Markdown in a
/// translated sentence would also read the stars and brackets of a file's name.
enum StrongNames {
    /// Characters for private use, which no name shows, around each strong part.
    private static let start: Character = "\u{E000}"
    private static let end: Character = "\u{E001}"

    /// `name`, marked to be strong in a sentence given to `text`.
    static func mark(_ name: String) -> String { "\(start)\(name)\(end)" }

    /// `sentence` with its marked parts strong and the marks gone.
    static func text(_ sentence: String) -> AttributedString {
        var result = AttributedString()
        var part = ""
        func close(isStrong: Bool) {
            var piece = AttributedString(part)
            if isStrong { piece.inlinePresentationIntent = .stronglyEmphasized }
            result += piece
            part = ""
        }
        for character in sentence {
            switch character {
            case start: close(isStrong: false)
            case end: close(isStrong: true)
            default: part.append(character)
            }
        }
        close(isStrong: false)
        return result
    }
}
