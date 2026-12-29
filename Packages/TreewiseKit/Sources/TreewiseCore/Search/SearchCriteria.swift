/// What a search asks: words in the name, and filters (ADR 0202).
public struct SearchCriteria: Sendable, Equatable {
    /// What is typed: words that all have to be in the name, in any order, with `*` for any
    /// text and `?` for one character.
    public var text: String
    /// The kind asked for; `nil` for any.
    public var kind: SearchKind?
    /// When the item was last changed; `nil` for any time.
    public var date: SearchDate?
    /// How large the file is; `nil` for any size.
    public var size: SearchSize?

    /// Creates a search; without anything it asks nothing.
    public init(
        text: String = "", kind: SearchKind? = nil, date: SearchDate? = nil,
        size: SearchSize? = nil
    ) {
        self.text = text
        self.kind = kind
        self.date = date
        self.size = size
    }

    /// How many filters are on.
    public var filterCount: Int {
        [kind != nil, date != nil, size != nil].count { $0 }
    }

    /// Whether a filter is on.
    public var hasFilters: Bool { filterCount > 0 }

    /// Whether the search asks anything.
    public var isActive: Bool { hasFilters || !words.isEmpty }

    /// The words typed.
    var words: [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }
}
