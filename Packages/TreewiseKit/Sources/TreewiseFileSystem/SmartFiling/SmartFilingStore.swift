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
    /// The file that holds the limit the user chose, beside the folders' files.
    private static let limitFile = "Limit.txt"
    /// The limits the user may choose, in bytes (ADR 0192).
    public static let limits = [50_000_000, 100_000_000, 250_000_000, 500_000_000]
    /// The limit until the user chooses another.
    public static let usualLimit = 100_000_000

    private let directory: URL
    private var chosenLimit: Int?

    /// Creates a store that keeps its files in `directory`, made when the first is kept.
    public init(directory: URL) {
        self.directory = directory
    }

    /// How much may be kept of all folders together, on this Mac (ADR 0192).
    public var limit: Int {
        if let chosenLimit { return chosenLimit }
        let url = directory.appendingPathComponent(Self.limitFile)
        let read = (try? String(contentsOf: url, encoding: .utf8))
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let limit = read ?? Self.usualLimit
        chosenLimit = limit
        return limit
    }

    /// Chooses the limit. Nothing kept goes for a limit below it; what is kept next is
    /// refused while all of it is over.
    public func setLimit(_ bytes: Int) {
        chosenLimit = bytes
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try String(bytes).write(
                to: directory.appendingPathComponent(Self.limitFile), atomically: true,
                encoding: .utf8)
        } catch {
            Self.logger.error("Limit not kept: \(error.localizedDescription)")
        }
    }

    /// How many bytes are kept of the folder with this id; 0 for none.
    public func kept(ofFolder id: String) -> Int {
        size(of: file(of: id))
    }

    /// How many bytes are kept of all folders.
    public func keptInAll() -> Int {
        keptFiles().reduce(0) { $0 + size(of: $1) }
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
    /// - Throws: `SmartFilingProblem.tooMuch` where the folder grows and all that is kept
    ///   would pass the limit, which keeps nothing new; a folder that does not grow may be
    ///   kept again past a lower limit, which removes nothing (ADR 0192). Another error when
    ///   it cannot be written, as on a full disk.
    public func keep(_ knowledge: SmartFilingKnowledge, forFolder id: String) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(knowledge)
        let file = file(of: id)
        let before = size(of: file)
        guard data.count <= before || keptInAll() - before + data.count <= limit else {
            throw SmartFilingProblem.tooMuch
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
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
        for file in keptFiles() where !kept.contains(file.lastPathComponent) {
            delete(file)
        }
    }

    /// The files of the folders.
    private func keptFiles() -> [URL] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == Self.pathExtension }
    }

    private func size(of file: URL) -> Int {
        (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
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
