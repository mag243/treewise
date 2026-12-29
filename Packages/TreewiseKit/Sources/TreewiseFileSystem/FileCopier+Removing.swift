import Darwin
import Foundation
import TreewiseCore
import os

/// What `FileCopier` does with locks, and with copies and sources that have to go.
extension FileCopier {
    /// The flags that keep a file from being removed: Locked in Finder's Get Info, and the
    /// system's own.
    private static let keepingFlags = UInt32(
        UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND | SF_RESTRICTED)

    /// Runs `move`, which gives a copy its name. The copy of a locked file is locked too, and
    /// a locked file takes no other name: it is unlocked for as long as that takes.
    static func unlocking(
        _ partial: URL, whileItMovesTo destination: URL, _ move: () throws -> Void
    ) throws {
        let wasLocked = unlock(partial)
        try move()
        if wasLocked { lock(destination) }
    }

    /// Whether a file is Locked, as Finder's Get Info calls it.
    static func isLocked(_ file: URL) -> Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        return attributes?[.immutable] as? Bool == true
    }

    /// Unlocks a locked file Treewise made or takes back.
    ///
    /// - Returns: whether it was locked.
    @discardableResult
    static func unlock(_ file: URL) -> Bool {
        guard isLocked(file) else { return false }
        setLocked(false, file)
        return true
    }

    /// Locks a file again that `unlock` unlocked.
    static func lock(_ file: URL) { setLocked(true, file) }

    private static func setLocked(_ isLocked: Bool, _ file: URL) {
        do {
            try FileManager.default.setAttributes([.immutable: isLocked], ofItemAtPath: file.path)
        } catch {
            logger.error("A file's lock could not be changed: \(error.localizedDescription)")
        }
    }

    /// Removes a partial copy Treewise made itself; one it cannot remove is logged, as it
    /// stays behind, hidden, under its partial name.
    static func removePartial(_ partial: URL) {
        guard status(of: partial) != nil else { return }
        do {
            release(partial)
            let entries = FileManager.default.enumerator(
                at: partial, includingPropertiesForKeys: nil)
            while let entry = entries?.nextObject() as? URL { release(entry) }
            try FileManager.default.removeItem(at: partial)
        } catch {
            logger.error("A partial copy could not be removed: \(error.localizedDescription)")
        }
    }

    /// Takes from Treewise's own copy what it got from its source that keeps it from being
    /// removed: the lock, the access list, and a folder's refusal of changes.
    private static func release(_ copy: URL) {
        unlock(copy)
        guard let status = status(of: copy) else { return }
        if let list = acl_init(0) {
            acl_set_link_np(copy.path, ACL_TYPE_EXTENDED, list)
            acl_free(UnsafeMutableRawPointer(list))
        }
        if status.st_mode & S_IFMT == S_IFDIR { chmod(copy.path, S_IRWXU) }
    }

    /// The first item in `source`, or `source` itself, that cannot be removed: a locked one, or
    /// one in a folder that may not be changed. Removing a folder stops there, with what came
    /// before it gone.
    static func itemThatStays(in source: URL) -> URL? {
        guard access(source.deletingLastPathComponent().path, W_OK) == 0 else { return source }
        if stays(source) { return source }
        let entries = FileManager.default.enumerator(at: source, includingPropertiesForKeys: nil)
        while let entry = entries?.nextObject() as? URL {
            if stays(entry) { return entry }
        }
        return nil
    }

    private static func stays(_ item: URL) -> Bool {
        guard let status = status(of: item) else { return false }
        if status.st_flags & keepingFlags != 0 { return true }
        guard status.st_mode & S_IFMT == S_IFDIR else { return false }
        return access(item.path, W_OK | X_OK) != 0
    }

    /// Removes the source of a verified copy (ADR 0004). When that stops partway, for a reason
    /// `itemThatStays` cannot see, what is gone comes back from the copy, and the copy goes.
    ///
    /// Postcondition: either the source is gone, or it is whole and the copy is gone; when it
    /// cannot be made whole, the copy stays.
    static func remove(_ source: URL, copiedTo copy: URL) throws {
        do {
            try FileManager.default.removeItem(at: source)
        } catch {
            do {
                try refill(source, from: copy)
                if footprint(of: source) == footprint(of: copy) { removePartial(copy) }
            } catch {
                logger.error("A source is not whole again: \(error.localizedDescription)")
            }
            throw error
        }
    }

    /// Copies what `place` lacks from `copy`.
    private static func refill(_ place: URL, from copy: URL) throws {
        guard let there = status(of: place) else {
            var copied: Int64 = 0
            return try copyTree(
                copy, to: place, onFile: { _, _ in }, control: TransferControl(), copied: &copied)
        }
        guard there.st_mode & S_IFMT == S_IFDIR else { return }
        for child in try FileManager.default.contentsOfDirectory(
            at: copy, includingPropertiesForKeys: nil)
        {
            try refill(place.appendingPathComponent(child.lastPathComponent), from: child)
        }
    }

    /// What the disk says of the item itself, also of a link that leads nowhere.
    private static func status(of item: URL) -> stat? {
        var status = stat()
        return lstat(item.path, &status) == 0 ? status : nil
    }
}
