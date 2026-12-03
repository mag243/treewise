import Foundation
import TreewiseCore
import os

/// What modules found in files' contents, kept so a file is not read again (ADR 0059): the
/// values only, never the contents. An entry belongs to a file, by its volume and file
/// identifier, which survive a rename, a module, and how it read the file: its pages and
/// the user's Recognition list (ADR 0159); it is used only
/// while the file's size and the date its contents changed still match. A new Treewise
/// build or extraction, `generation`, makes every entry stale, as the modules ship in it.
///
/// It lives in the app's `Caches` folder, so the system may clear it, and never leaves the
/// device. The least recently used entries go first beyond `maximumEntries`.
public actor ContentValuesCache: ContentValuesKeeping {
    /// The most entries kept.
    public static let maximumEntries = 2000
    /// The version of how Treewise extracts contents; part of `generation`.
    public static let extractionVersion = 3

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "ContentValuesCache")

    private struct Key: Hashable, Codable {
        let volume: String
        let file: UInt64
        let module: String
        let reading: ContentReading
    }

    private struct Entry: Codable {
        let key: Key
        let size: Int64?
        let modified: Date?
        let values: [String: NameTemplate.Value]
        var lastUsed: Date
    }

    private struct Stored: Codable {
        let generation: String
        let entries: [Entry]
    }

    private let file: URL
    private let generation: String
    private let limit: Int
    private let now: @Sendable () -> Date
    private var entries: [Key: Entry]?

    /// A cache kept in `file`, for this build's `generation`.
    ///
    /// Precondition: `maximumEntries` is positive.
    public init(
        file: URL, generation: String, maximumEntries: Int = maximumEntries,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        precondition(maximumEntries > 0, "maximumEntries is positive")
        self.file = file
        self.generation = generation
        self.limit = maximumEntries
        self.now = now
    }

    /// The cache in the app's `Caches` folder, for the build `build`.
    public static func inCaches(build: String) -> ContentValuesCache? {
        guard
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
                .first
        else { return nil }
        return ContentValuesCache(
            file: caches.appending(path: "ContentValues.plist"),
            generation: "\(build)-\(extractionVersion)")
    }

    /// What `module` found in `item` reading it as `reading` says, if kept and still current.
    public func values(of item: FileItem, module: String, reading: ContentReading)
        -> [String: NameTemplate.Value]?
    {
        guard let key = key(of: item, module: module, reading: reading),
            var entry = loaded()[key]
        else { return nil }
        guard entry.size == item.size, entry.modified == item.modified else {
            entries?[key] = nil
            return nil
        }
        entry.lastUsed = now()
        entries?[key] = entry
        return entry.values
    }

    /// Keeps what `module` found in `item` reading it as `reading` says.
    public func keep(
        _ values: [String: NameTemplate.Value], of item: FileItem, module: String,
        reading: ContentReading
    ) {
        guard let key = key(of: item, module: module, reading: reading) else { return }
        var all = loaded()
        all[key] = Entry(
            key: key, size: item.size, modified: item.modified, values: values,
            lastUsed: now())
        if all.count > limit {
            let oldest = all.values.sorted { $0.lastUsed < $1.lastUsed }.prefix(all.count - limit)
            for entry in oldest { all[entry.key] = nil }
        }
        entries = all
        save()
    }

    /// Forgets every entry, as Settings' button does: its file is written empty, as it is
    /// Treewise's own and no user's file to remove.
    public func empty() {
        entries = [:]
        save()
    }

    /// How many entries it keeps.
    public var count: Int { loaded().count }
    /// How many files it keeps values of, whatever module read them and however, as
    /// Settings shows it.
    public var fileCount: Int {
        Set(loaded().keys.map { "\($0.volume)/\($0.file)" }).count
    }
    /// Whether it keeps no entry.
    public var isEmpty: Bool { loaded().isEmpty }

    private func key(of item: FileItem, module: String, reading: ContentReading) -> Key? {
        let url = URL(fileURLWithPath: item.id.rawValue)
        guard let identifier = try? url.resourceValues(forKeys: [.fileIdentifierKey]).fileIdentifier
        else { return nil }
        return Key(
            volume: item.volume.rawValue, file: identifier, module: module, reading: reading)
    }

    private func loaded() -> [Key: Entry] {
        if let entries { return entries }
        var read: [Key: Entry] = [:]
        if let data = try? Data(contentsOf: file),
            let stored = try? PropertyListDecoder().decode(Stored.self, from: data),
            stored.generation == generation
        {
            for entry in stored.entries { read[entry.key] = entry }
        }
        entries = read
        return read
    }

    private func save() {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let stored = Stored(generation: generation, entries: Array((entries ?? [:]).values))
            try encoder.encode(stored).write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Keeping what add-ons found failed: \(error.localizedDescription)")
        }
    }
}
