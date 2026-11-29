import Foundation

/// Which items a command applies to (ADR 0155): folders and files, each line with its own
/// checkbox and its own name patterns, such as `*.png, *.jpg`. A command applies when every
/// item matches its own line, as a drag with one item that cannot go is refused (ADR 0003).
public struct CommandScope: Codable, Hashable, Sendable {
    /// Why a scope applies to nothing.
    public enum Problem: Error, Hashable, Sendable {
        /// Neither folders nor files are ticked.
        case nothingTicked
        /// A ticked line holds an empty pattern, as between two commas.
        case emptyPattern
    }

    /// An item a command is for: the selection, or with nothing selected the folder shown.
    public struct Item: Hashable, Sendable {
        /// The item's name.
        public let name: String
        /// Whether it is a folder, matched against the folders' line, else the files'.
        public let isFolder: Bool

        /// An item named `name`.
        public init(name: String, isFolder: Bool) {
            self.name = name
            self.isFolder = isFolder
        }
    }

    /// The pattern that matches every name.
    public static let everyName = "*"
    /// Folders and files of every name, a new command's scope.
    public static let anything = CommandScope(
        folders: true, folderNames: everyName, files: true, fileNames: everyName)

    /// Whether it applies to folders.
    public var folders: Bool
    /// The folders' name patterns, divided by commas.
    public var folderNames: String
    /// Whether it applies to files.
    public var files: Bool
    /// The files' name patterns, divided by commas.
    public var fileNames: String

    /// A scope of these lines.
    public init(folders: Bool, folderNames: String, files: Bool, fileNames: String) {
        self.folders = folders
        self.folderNames = folderNames
        self.files = files
        self.fileNames = fileNames
    }

    /// The first problem, or nil.
    public var problem: Problem? {
        guard folders || files else { return .nothingTicked }
        let ticked = (folders ? [folderNames] : []) + (files ? [fileNames] : [])
        let hasEmpty = ticked.contains { Self.patterns(in: $0).contains("") }
        return hasEmpty ? .emptyPattern : nil
    }

    /// Whether it applies to every one of `items`; never with a problem.
    public func applies(to items: [Item]) -> Bool {
        guard problem == nil else { return false }
        return items.allSatisfy { item in
            item.isFolder
                ? folders && Self.matches(item.name, folderNames)
                : files && Self.matches(item.name, fileNames)
        }
    }

    private static func patterns(in text: String) -> [String] {
        text.split(separator: ",", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
    }

    private static func matches(_ name: String, _ text: String) -> Bool {
        let key = Array(ConflictResolver.comparisonKey(name))
        return patterns(in: text).contains {
            NamePattern.matches(key, Array(ConflictResolver.comparisonKey($0)))
        }
    }
}
