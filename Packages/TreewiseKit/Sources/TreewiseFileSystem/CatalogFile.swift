import CryptoKit
import Foundation
import TreewiseCore
import os

/// The file that keeps the list of one cloud location (ADR 0218): names, kinds, dates and
/// sizes, never what is in a file. It is in a folder of Treewise's own in `Caches`, so it is
/// in no backup and the system may clear it.
public struct CatalogFile: CatalogKeeping {
    /// The version of the format; a file of another version is not used.
    static let format = 2
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "CatalogFile")
    private static let ending = "plist"

    let file: URL
    private let root: FileItem.ID

    /// The file of the location `root` in `folder`.
    public init(root: FileItem.ID, in folder: URL) {
        self.root = root
        file = folder.appendingPathComponent(Self.name(of: root))
    }

    /// The folder in `Caches` that holds the lists.
    public static var standardFolder: URL {
        URL.cachesDirectory.appendingPathComponent("CloudFolders", isDirectory: true)
    }

    /// Empties the lists in `folder` of every location but `roots`.
    public static func emptyAll(in folder: URL, except roots: [FileItem.ID]) {
        let kept = Set(roots.map(name(of:)))
        let files = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey])
        for file in files ?? []
        where file.pathExtension == ending && !kept.contains(file.lastPathComponent) {
            empty(file)
        }
    }

    private static func empty(_ file: URL) {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0
        else { return }
        do {
            try Data().write(to: file)
        } catch {
            logger.error("Emptying a cloud list failed: \(error.localizedDescription)")
        }
    }

    /// Empties the list, if there is one, as its location was removed.
    public func empty() { Self.empty(file) }

    public func read() async -> CatalogRecord? {
        guard let data = try? Data(contentsOf: file),
            let stored = try? PropertyListDecoder().decode(Stored.self, from: data),
            stored.format == Self.format, stored.root == root.rawValue
        else { return nil }
        return CatalogRecord(
            root: root, folders: stored.folders.map(\.folder),
            hasStarted: stored.hasStarted, endedAt: stored.endedAt)
    }

    public func write(_ record: CatalogRecord) async {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let stored = Stored(
                format: Self.format, root: root.rawValue,
                folders: record.folders.map(StoredFolder.init),
                hasStarted: record.hasStarted, endedAt: record.endedAt)
            try encoder.encode(stored).write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Keeping a cloud list failed: \(error.localizedDescription)")
        }
    }

    /// A name that says nothing of the location, and fits however long its path is.
    private static func name(of root: FileItem.ID) -> String {
        let digest = SHA256.hash(data: Data(root.rawValue.utf8))
        return digest.map { String(format: "%02x", $0) }.joined() + ".\(ending)"
    }
}

/// The file's content.
private struct Stored: Codable {
    let format: Int
    let root: String
    let folders: [StoredFolder]
    let hasStarted: Bool
    let endedAt: Date?
}

private struct StoredFolder: Codable {
    let path: String
    let volume: String
    let readAt: Date?
    let items: [StoredItem]

    init(_ folder: CatalogRecord.Folder) {
        path = folder.id.rawValue
        volume = folder.items.first?.volume.rawValue ?? ""
        readAt = folder.readAt
        items = folder.items.compactMap(StoredItem.init)
    }

    var folder: CatalogRecord.Folder {
        let id = FileItem.ID(path)
        return CatalogRecord.Folder(
            id: id, readAt: readAt, items: items.map { $0.item(in: id, on: VolumeID(volume)) })
    }
}

/// An item, without what its folder says already.
private struct StoredItem: Codable {
    private enum Kind: String, Codable {
        case folder, file, package, cloud
    }

    private let file: String
    /// The name shown, where it is not the file's.
    private let name: String?
    private let kind: Kind
    private let modified: Date?
    private let created: Date?
    private let added: Date?
    private let size: Int64?
    private let description: String?
    private let hidden: Bool
    private let online: Bool

    /// Nil for another volume, which is not part of the location.
    init?(_ item: FileItem) {
        switch item.kind {
        case .folder, .home: kind = .folder
        case .file: kind = .file
        case .package: kind = .package
        case .cloud: kind = .cloud
        case .volume, .computer: return nil
        }
        file = item.id.rawValue.split(separator: "/").last.map(String.init) ?? item.name
        name = item.name == file ? nil : item.name
        modified = item.modified
        created = item.created
        added = item.added
        size = item.size
        description = item.kindDescription
        hidden = item.isHidden
        online = item.isOnlyOnline
    }

    func item(in folder: FileItem.ID, on volume: VolumeID) -> FileItem {
        let shown: ItemKind =
            switch kind {
            case .folder: .folder
            case .file: .file
            case .package: .package
            case .cloud: .cloud
            }
        var item = FileItem(
            id: FileItem.ID(folder.rawValue + "/" + file), name: name ?? file, kind: shown,
            parentID: folder, volume: volume, modified: modified, size: size,
            kindDescription: description, isHidden: hidden)
        item.created = created
        item.added = added
        item.isOnlyOnline = online
        return item
    }
}
