import TreewiseCore

/// Keeps what modules found in contents in memory, by item, module and reading, for tests of
/// what uses the cache.
public actor MemoryContentValues: ContentValuesKeeping {
    private struct Key: Hashable {
        let item: FileItem.ID
        let module: String
        let reading: ContentReading
    }

    private var kept: [Key: ContentFindings] = [:]

    /// An empty cache.
    public init() {}

    /// How many entries it keeps.
    public var count: Int { kept.count }
    /// Whether it keeps no entry.
    public var isEmpty: Bool { kept.isEmpty }

    public func findings(of item: FileItem, module: String, reading: ContentReading)
        -> ContentFindings?
    {
        kept[Key(item: item.id, module: module, reading: reading)]
    }

    public func keep(
        _ findings: ContentFindings, of item: FileItem, module: String, reading: ContentReading
    ) {
        kept[Key(item: item.id, module: module, reading: reading)] = findings
    }
}
