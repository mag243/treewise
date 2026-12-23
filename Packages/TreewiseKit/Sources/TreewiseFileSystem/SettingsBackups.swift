import Foundation

/// Copies of Treewise's own settings folder and preferences, made before a test version
/// first runs, as it may keep them in a form an older Treewise cannot read (ADR 0201). The
/// last few are kept. One is put back as Treewise quits, so an older version can be opened after.
/// None of the user's files is part of it.
public struct SettingsBackups: Sendable {
    /// One copy.
    public struct Backup: Hashable, Sendable {
        /// The version that made the settings.
        public let version: String
        /// When it was made.
        public let date: Date
        let folder: URL
    }

    /// What says of a copy which version made it and when.
    private struct Note: Codable {
        let version: String
        let date: Date
    }

    private static let mostKept = 3
    private static let noteName = "backup.json"
    private static let preferencesName = "preferences.plist"
    private static let settingsName = "Settings"
    /// Holds the name of the copy to put back.
    private static let askedName = "restore"

    private let settings: URL
    private let directory: URL
    private var asked: URL { directory.appendingPathComponent(Self.askedName) }

    /// Copies of the folder `settings`, kept in `directory`, which is not inside it.
    public init(of settings: URL, in directory: URL) {
        self.settings = settings
        self.directory = directory
    }

    /// The copies there are, newest first.
    public func all() -> [Backup] {
        let folders =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard
                let data = try? Data(
                    contentsOf: folder.appendingPathComponent(Self.noteName)),
                let note = try? JSONDecoder().decode(Note.self, from: data)
            else { return nil }
            return Backup(version: note.version, date: note.date, folder: folder)
        }
        .sorted { $0.date > $1.date }
    }

    /// Copies the settings and `preferences`, made by `version`, and lets the oldest copy go
    /// when there are more than are kept.
    @discardableResult
    public func make(version: String, preferences: [String: Any], now: Date) throws -> Backup {
        let files = FileManager.default
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        if files.fileExists(atPath: settings.path) {
            try files.copyItem(at: settings, to: folder.appendingPathComponent(Self.settingsName))
        }
        try PropertyListSerialization.data(
            fromPropertyList: preferences, format: .binary, options: 0
        ).write(to: folder.appendingPathComponent(Self.preferencesName))
        // Last, so a copy that was broken off counts as none.
        try JSONEncoder().encode(Note(version: version, date: now))
            .write(to: folder.appendingPathComponent(Self.noteName))
        for old in all().dropFirst(Self.mostKept) { try? files.removeItem(at: old.folder) }
        return Backup(version: version, date: now, folder: folder)
    }

    /// Notes that `backup` is to be put back.
    public func askToRestore(_ backup: Backup) throws {
        try Data(backup.folder.lastPathComponent.utf8).write(to: asked, options: .atomic)
    }

    /// Puts back the copy asked for and returns its preferences, for the app to take, or nil
    /// when none is. What it replaces, made by `version` with `preferences`, is copied
    /// first. To be called when nothing reads or writes the settings: as Treewise quits, or, when
    /// that was broken off, as it starts.
    public func restoreIfAsked(version: String, preferences: [String: Any], now: Date) throws
        -> [String: Any]?
    {
        let files = FileManager.default
        guard let name = try? String(contentsOf: asked, encoding: .utf8) else { return nil }
        try files.removeItem(at: asked)
        guard let backup = all().first(where: { $0.folder.lastPathComponent == name }) else {
            return nil
        }
        // Beside the settings first, as the copy made now may push the one asked for out.
        let copy = backup.folder.appendingPathComponent(Self.settingsName)
        let ready = directory.appendingPathComponent(Self.settingsName, isDirectory: true)
        try? files.removeItem(at: ready)
        let hasSettings = files.fileExists(atPath: copy.path)
        if hasSettings { try files.copyItem(at: copy, to: ready) }
        let kept = try PropertyListSerialization.propertyList(
            from: Data(
                contentsOf: backup.folder.appendingPathComponent(Self.preferencesName)),
            format: nil)
        try make(version: version, preferences: preferences, now: now)
        if files.fileExists(atPath: settings.path) { try files.removeItem(at: settings) }
        if hasSettings { try files.moveItem(at: ready, to: settings) }
        return kept as? [String: Any] ?? [:]
    }
}
