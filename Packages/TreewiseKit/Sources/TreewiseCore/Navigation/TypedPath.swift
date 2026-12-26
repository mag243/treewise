import Foundation

/// A path typed in the address bar or in Go to Folder (ADR 0208): where it points, and the
/// name at its end that may be unfinished. Paths are POSIX paths; whether a folder is there
/// and inside the boundary (ADR 0019) is for the caller to check.
public enum TypedPath {
    private static let separator: Character = "/"
    private static let homePrefix = "~"

    /// The absolute path `text` names, or `nil` when it names none.
    ///
    /// Spaces around it are ignored; `~` and `~/…` start at `home`; a path
    /// that starts with neither `/` nor `~` is relative to `current`; `.` and
    /// `..` are resolved, never above `/`; repeated and trailing slashes go.
    /// `~user` is not supported and names nothing.
    public static func resolve(_ text: String, home: String, current: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let absolute: String
        if trimmed == homePrefix || trimmed.hasPrefix(homePrefix + String(separator)) {
            absolute = home + trimmed.dropFirst(homePrefix.count)
        } else if trimmed.hasPrefix(homePrefix) {
            return nil
        } else if trimmed.first == separator {
            absolute = trimmed
        } else {
            absolute = current + String(separator) + trimmed
        }
        return standardized(absolute)
    }

    /// `text` cut into the folders before its last name, with their slash, and that name, which
    /// may be unfinished; the name is empty after a slash, and for `~`, `.` and `..`, which
    /// name a whole folder.
    public static func cut(_ text: String) -> (folders: String, name: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let start =
            trimmed.lastIndex(of: separator).map(trimmed.index(after:)) ?? trimmed.startIndex
        let name = String(trimmed[start...])
        guard ![homePrefix, ".", ".."].contains(name) else {
            return (trimmed + String(separator), "")
        }
        return (String(trimmed[..<start]), name)
    }

    /// Whether `name` starts with `partial`, whatever the case and the accents.
    public static func starts(_ name: String, with partial: String) -> Bool {
        name.range(of: partial, options: [.caseInsensitive, .diacriticInsensitive, .anchored])
            != nil
    }

    /// `path` with `.` and `..` resolved and without empty components.
    private static func standardized(_ path: String) -> String {
        var components: [Substring] = []
        for component in path.split(separator: separator) {
            switch component {
            case ".": continue
            case "..": _ = components.popLast()
            default: components.append(component)
            }
        }
        return String(separator) + components.joined(separator: String(separator))
    }
}
