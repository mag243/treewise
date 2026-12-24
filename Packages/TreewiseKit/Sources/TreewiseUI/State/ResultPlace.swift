import TreewiseCore

/// Where a search's result is, as the list's Folder column says it (ADR 0202).
public enum ResultPlace {
    private static let separator = " ▸ "

    /// The way from the folder searched to `place`, a result's folder: `2025 ▸ Invoices`;
    /// `nil` when it is that folder itself.
    public static func text(of place: FileItem.ID, below folder: FileItem.ID) -> String? {
        guard place != folder else { return nil }
        let start = folder.rawValue.hasSuffix("/") ? folder.rawValue : folder.rawValue + "/"
        let path = place.rawValue
        let way = path.hasPrefix(start) ? path.dropFirst(start.count) : path[...]
        return way.split(separator: "/").joined(separator: separator)
    }
}
