import Foundation

/// The sample files to try Treewise with (ADR 0178): a tree of made-up documents, photos
/// and work files, named in English, Dutch or German, each a file that opens. The App
/// Store's screenshots show the same tree (ADR 0118), with the kinds of the listing.
///
/// The tree is made only where its folder is missing or empty, so what the user changed in
/// it stays as it is.
public struct SampleTree: Sendable {
    /// A name in each language of the app.
    public struct Name: Sendable {
        let en: String
        let nl: String
        let de: String

        /// Creates a name from its three forms.
        public init(en: String, nl: String, de: String) {
            self.en = en
            self.nl = nl
            self.de = de
        }

        /// The name in `language`, a language code; English for any other than nl and de.
        public func text(in language: String) -> String {
            switch language {
            case "nl": nl
            case "de": de
            default: en
            }
        }
    }

    /// A folder or a file of the tree.
    public struct Entry: Sendable {
        /// The names from the tree's top down to the entry.
        public let path: [Name]
        /// Whether it is a folder.
        public let isFolder: Bool
        /// How long before the making the entry was last changed.
        public let age: TimeInterval
        /// The size the screenshots give a file whose kind they do not make whole.
        public let bytes: Int
        /// When a photo was taken or a document written, `yyyy:MM:dd HH:mm:ss` as in EXIF
        /// data, kept inside the file.
        public var captured: String?
        /// Whether the samples alone hold it, and the screenshots do not.
        public var isForSamplesOnly = false

        static func folder(_ path: Name..., age: TimeInterval) -> Entry {
            Entry(path: path, isFolder: true, age: age, bytes: 0)
        }

        static func file(_ path: Name..., age: TimeInterval, bytes: Int) -> Entry {
            Entry(path: path, isFolder: false, age: age, bytes: bytes)
        }

        static func photo(_ path: Name..., age: TimeInterval, captured: String) -> Entry {
            Entry(path: path, isFolder: false, age: age, bytes: 0, captured: captured)
        }

        static func samplesFolder(_ path: Name..., age: TimeInterval) -> Entry {
            Entry(path: path, isFolder: true, age: age, bytes: 0, isForSamplesOnly: true)
        }

        static func invoice(_ path: Name..., age: TimeInterval, written: String) -> Entry {
            Entry(
                path: path, isFolder: false, age: age, bytes: 0, captured: written,
                isForSamplesOnly: true)
        }
    }

    /// The name of the samples' folder on disk, the same in every language, so the folder
    /// is found again after the device's language changes.
    public static let folderName = "Samples"

    /// The kinds the samples hold in place of those of the screenshots that cannot be made
    /// whole without their own programs.
    private static let kindsMadeWhole = [
        "xlsx": "csv", "numbers": "csv", "docx": "rtf", "key": "pdf",
    ]

    /// The language of the names: en, nl or de.
    public let language: String

    /// Creates the tree in `language`, a language code; any other than nl and de is English.
    public init(language: String) {
        self.language = ["nl", "de"].contains(language) ? language : "en"
    }

    /// Whether nothing is at `folder`, or a folder that holds nothing the user sees.
    public static func isMissingOrEmpty(_ folder: URL) -> Bool {
        let manager = FileManager.default
        var isFolder: ObjCBool = false
        guard manager.fileExists(atPath: folder.path, isDirectory: &isFolder) else { return true }
        guard isFolder.boolValue else { return false }
        let contents = try? manager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return contents?.isEmpty ?? false
    }

    /// Makes the tree at `folder` when that is missing or empty, its files dated before
    /// `now`, and returns whether it did. The tree is made aside and put in place whole, so
    /// a making cut short leaves nothing behind at `folder`.
    ///
    /// - Throws: when a file cannot be written or the tree cannot be put in place.
    @discardableResult
    public func make(at folder: URL, now: Date = .now) throws -> Bool {
        guard Self.isMissingOrEmpty(folder) else { return false }
        let manager = FileManager.default
        let parent = folder.deletingLastPathComponent()
        try manager.createDirectory(at: parent, withIntermediateDirectories: true)
        // A folder of the system's for items about to be put in place, on the same volume;
        // what a making cut short leaves there, the system clears.
        let tree = try manager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: parent,
            create: true)
        try write(to: tree, now: now)
        if manager.fileExists(atPath: folder.path) {
            _ = try manager.replaceItemAt(folder, withItemAt: tree)
        } else {
            try manager.moveItem(at: tree, to: folder)
        }
        return true
    }

    /// The name of `entry` in the samples: its own, with a kind that is made whole.
    func name(of entry: Entry) -> [String] {
        entry.path.map { name in
            let text = name.text(in: language) as NSString
            guard !entry.isFolder, let kind = Self.kindsMadeWhole[text.pathExtension] else {
                return text as String
            }
            return text.deletingPathExtension + "." + kind
        }
    }

    private func write(to tree: URL, now: Date) throws {
        let manager = FileManager.default
        let entries = Self.entries.map { entry in
            (entry: entry, url: name(of: entry).reduce(tree) { $0.appendingPathComponent($1) })
        }
        for top in Self.tops {
            try manager.createDirectory(
                at: tree.appendingPathComponent(top.text(in: language)),
                withIntermediateDirectories: true)
        }
        for (entry, url) in entries {
            if entry.isFolder {
                try manager.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try SampleDocuments(language: language).data(for: entry, at: url, now: now)
                    .write(to: url)
            }
        }
        // A file written into a folder changes the folder's date, so dates come last, the
        // deepest first.
        for (entry, url) in entries.sorted(by: { $0.entry.path.count > $1.entry.path.count }) {
            try manager.setAttributes(
                [.modificationDate: now - entry.age], ofItemAtPath: url.path)
        }
    }
}
