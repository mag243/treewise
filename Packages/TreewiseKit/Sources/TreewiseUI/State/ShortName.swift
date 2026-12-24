import Foundation

/// A file's or folder's name on one line where a long one does not fit: words go from the
/// middle, as the start and the end tell names apart, and never half a word where there is
/// another way.
public enum ShortName {
    /// The most characters a name keeps in a question.
    public static let most = 40
    /// The most it keeps in a sheet's title, which is one line.
    public static let mostInTitle = 30
    private static let gap = "…"

    /// `name`, shortened when it has more than `most` characters.
    public static func text(_ name: String, most: Int = Self.most) -> String {
        text(name) { $0.count <= most }
    }

    /// `name`, or the longest shortening of it that `fits`.
    public static func text(_ name: String, fits: (String) -> Bool) -> String {
        guard !fits(name) else { return name }
        return byWords(name, fits: fits) ?? byCharacters(name, fits: fits)
    }

    /// An old and a new name that stand side by side in `room`, as `width` measures: a name
    /// that needs less than half leaves the rest to the other.
    public static func pair(
        _ old: String, _ new: String, room: Double, width: (String) -> Double
    ) -> (old: String, new: String) {
        let most = max(room / 2, room - width(new))
        let shortOld = text(old) { width($0) <= most }
        let left = room - width(shortOld)
        return (shortOld, text(new) { width($0) <= left })
    }

    /// The first words and the last with a gap between them, as many as fit, the start and
    /// the end in turn; nil when not even one of each fits.
    private static func byWords(_ name: String, fits: (String) -> Bool) -> String? {
        let words = name.split(separator: " ")
        guard words.count > 2 else { return nil }
        func short(_ start: Int, _ end: Int) -> String {
            (words.prefix(start) + [Substring(gap)] + words.suffix(end)).joined(separator: " ")
        }
        var (start, end) = (1, 1)
        guard fits(short(start, end)) else { return nil }
        while start + end < words.count - 1 {
            let isStartNext = start <= end
            if fits(isStartNext ? short(start + 1, end) : short(start, end + 1)) {
                if isStartNext { start += 1 } else { end += 1 }
            } else if fits(isStartNext ? short(start, end + 1) : short(start + 1, end)) {
                if isStartNext { end += 1 } else { start += 1 }
            } else {
                break
            }
        }
        return short(start, end)
    }

    private static func byCharacters(_ name: String, fits: (String) -> Bool) -> String {
        var kept = name.count - 1
        while kept > 0 {
            let start = name.prefix((kept + 1) / 2).trimmingCharacters(in: .whitespaces)
            let end = name.suffix(kept / 2).trimmingCharacters(in: .whitespaces)
            if fits(start + gap + end) { return start + gap + end }
            kept -= 1
        }
        return gap
    }
}
