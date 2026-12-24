import Foundation

/// Tells which items meet a search, prepared once for many items (ADR 0202).
public struct SearchMatcher: Sendable {
    private let words: [String]
    private let patterns: [WildcardPattern]
    private let kind: SearchKind?
    private let dates: DateInterval?
    private let size: SearchSize?

    /// Prepares `search`, whose dates count from `now`.
    public init(_ search: SearchCriteria, now: Date, calendar: Calendar) {
        words = search.words.filter { WildcardPattern($0) == nil }
        patterns = search.words.compactMap(WildcardPattern.init)
        kind = search.kind
        dates = search.date?.interval(at: now, in: calendar)
        size = search.size
    }

    /// Whether `item` meets everything the search asks. What is not known of it, such as
    /// a folder's size, meets no filter that asks for it.
    public func matches(_ item: FileItem) -> Bool {
        if let kind, !kind.matches(item) { return false }
        if let size, !(item.size.map(size.contains) ?? false) { return false }
        if let dates {
            guard let modified = item.modified, modified >= dates.start, modified < dates.end
            else { return false }
        }
        return words.allSatisfy { item.name.localizedCaseInsensitiveContains($0) }
            && patterns.allSatisfy { $0.matches(name: item.name) }
    }
}
