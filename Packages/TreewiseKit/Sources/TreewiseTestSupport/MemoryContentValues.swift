import TreewiseCore

/// Keeps what modules found in contents in memory, by item, module and reading, for tests of
/// what uses the cache.
public actor MemoryContentValues: ContentValuesKeeping {
    private struct Key: Hashable {
        let item: FileItem.ID
        let module: String
        let reading: ContentReading
    }

    private var kept: [Key: [String: NameTemplate.Value]] = [:]

    /// An empty cache.
    public init() {}

    /// How many entries it keeps.
    public var count: Int { kept.count }
    /// Whether it keeps no entry.
    public var isEmpty: Bool { kept.isEmpty }

    public func values(of item: FileItem, module: String, reading: ContentReading)
        -> [String: NameTemplate.Value]?
    {
        kept[Key(item: item.id, module: module, reading: reading)]
    }

    public func keep(
        _ values: [String: NameTemplate.Value], of item: FileItem, module: String,
        reading: ContentReading
    ) {
        kept[Key(item: item.id, module: module, reading: reading)] = values
    }
}
