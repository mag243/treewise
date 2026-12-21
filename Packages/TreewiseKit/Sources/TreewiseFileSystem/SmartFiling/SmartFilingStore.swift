import CryptoKit
import Foundation
import TreewiseCore
import TreewiseModuleInterface
import os

/// Keeps what was learned from the folders the user pointed at in Treewise's own folder, one
/// file for each (ADR 0189). It stays on this Mac, and goes at once when its folder is taken
/// off the list (ADR 0187). It is not in `Caches`, which macOS may empty.
public actor SmartFilingStore {
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "SmartFilingStore")
    private static let pathExtension = "plist"

    private let directory: URL

    /// Creates a store that keeps its files in `directory`, made when the first is kept.
    public init(directory: URL) {
        self.directory = directory
    }

    /// What is known of the folder with this id, nil for nothing, or for what another add-on
    /// or another version of `addOn` wrote.
    public func knowledge(ofFolder id: String, by addOn: SmartFilingAddOn) -> SmartFilingKnowledge?
    {
        guard let data = try? Data(contentsOf: file(of: id)), !data.isEmpty else { return nil }
        do {
            let knowledge = try PropertyListDecoder().decode(SmartFilingKnowledge.self, from: data)
            return knowledge.addOn == addOn ? knowledge : nil
        } catch {
            // The folder is read again, so a damaged file loses nothing.
            Self.logger.error("Knowledge unreadable: \(error.localizedDescription)")
            return nil
        }
    }

    /// Keeps what is known of the folder with this id, in place of what was.
    ///
    /// - Throws: when it cannot be written, as on a full disk.
    public func keep(_ knowledge: SmartFilingKnowledge, forFolder id: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(knowledge).write(to: file(of: id), options: .atomic)
    }

    /// Removes all that is known of a folder: its file goes for good, not to the Trash, which
    /// would keep what has to go (ADR 0187). It is Treewise's own, derived from the folder,
    /// which may be read again; ADR 0004 allows this store to remove it.
    public func remove(folder id: String) {
        delete(file(of: id))
    }

    /// Removes what is known of every folder but those with these ids.
    public func removeAll(except ids: Set<String>) {
        let kept = Set(ids.map { file(of: $0).lastPathComponent })
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files
        where file.pathExtension == Self.pathExtension && !kept.contains(file.lastPathComponent) {
            delete(file)
        }
    }

    private func delete(_ file: URL) {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            Self.logger.error("Knowledge not removed: \(error.localizedDescription)")
        }
    }

    /// The file for a folder's id. The id is read off the folder, where anything may have
    /// written it, so the file goes by its digest.
    private func file(of id: String) -> URL {
        let digest = SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest)
            .appendingPathExtension(Self.pathExtension)
    }
}
