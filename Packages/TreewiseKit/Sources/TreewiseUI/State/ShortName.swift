import Foundation

/// A file's or folder's name for a title or a question, which a long one would push out of
/// view: the middle goes, as the start and the end tell names apart.
public enum ShortName {
    /// The most characters a name keeps in a question.
    public static let most = 40
    /// The most it keeps in a sheet's title, which is one line.
    public static let mostInTitle = 30

    /// `name`, with `…` for its middle when it has more than `most` characters.
    public static func text(_ name: String, most: Int = Self.most) -> String {
        guard name.count > most else { return name }
        let kept = most - 1
        let start = name.prefix((kept + 1) / 2).trimmingCharacters(in: .whitespaces)
        let end = name.suffix(kept / 2).trimmingCharacters(in: .whitespaces)
        return start + "…" + end
    }
}
