#if os(macOS)
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseTestSupport

    @testable import TreewiseFileSystem

    /// Every way to transfer an item either works and is undone to the last detail, or changes
    /// nothing. On a disk image, whose Trash takes what is replaced or undone.
    @Suite(
        .tags(.crossVolume),
        .enabled(
            if: ProcessInfo.processInfo.environment["TREEWISE_CROSS_VOLUME"] == "1",
            "set TREEWISE_CROSS_VOLUME=1 (tools/build.sh crossvolume)"))
    struct CrossVolumeUndoTests: DiskImageTesting {
        private var manager: FileManager { .default }

        /// What is transferred.
        private enum Shape: CaseIterable {
            case file, lockedFile, folder, folderWithALockedFile, folderThatMayNotChange
        }

        private struct Case {
            let shape: Shape
            let mode: TransferMode
            let decision: ConflictDecision?
            let isOnAnotherVolume: Bool

            static var all: [Case] {
                Shape.allCases.flatMap { shape in
                    [TransferMode.move, .copy].flatMap { mode in
                        [nil, ConflictDecision.replace, .keepBoth].flatMap { decision in
                            [false, true].map {
                                Case(
                                    shape: shape, mode: mode, decision: decision,
                                    isOnAnotherVolume: $0)
                            }
                        }
                    }
                }
            }
        }

        private func setLocked(_ isLocked: Bool, _ url: URL) throws {
            try manager.setAttributes([.immutable: isLocked], ofItemAtPath: url.path)
        }

        /// Makes the item and gives what it is called.
        private func make(_ shape: Shape, in folder: URL) throws -> URL {
            let item = folder.appendingPathComponent("Item")
            guard shape != .file, shape != .lockedFile else {
                try Data("new".utf8).write(to: item)
                try setLocked(shape == .lockedFile, item)
                return item
            }
            let inner = item.appendingPathComponent("Inner")
            try manager.createDirectory(at: inner, withIntermediateDirectories: true)
            for name in ["a", "b", "c"] {
                try Data(name.utf8).write(to: item.appendingPathComponent(name))
                try Data(name.utf8).write(to: inner.appendingPathComponent(name))
            }
            if shape == .folderWithALockedFile {
                try setLocked(true, inner.appendingPathComponent("b"))
            }
            if shape == .folderThatMayNotChange {
                try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: inner.path)
            }
            return item
        }

        /// Every item below `folder`, hidden ones too, with its text and whether it is locked.
        private func tree(_ folder: URL) throws -> [String: String] {
            var tree: [String: String] = [:]
            for path in try manager.subpathsOfDirectory(atPath: folder.path) {
                let file = folder.appendingPathComponent(path)
                let text = try? String(contentsOf: file, encoding: .utf8)
                tree[path] = (text ?? "folder") + (FileCopier.isLocked(file) ? " locked" : "")
            }
            return tree
        }

        /// The same item on both volumes, so that the test may take away what it left.
        private func unlockAll(in folder: URL) throws {
            for path in try manager.subpathsOfDirectory(atPath: folder.path) {
                let file = folder.appendingPathComponent(path)
                try setLocked(false, file)
                var isFolder: ObjCBool = false
                if manager.fileExists(atPath: file.path, isDirectory: &isFolder), isFolder.boolValue
                {
                    try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
                }
            }
        }

        @Test func everyTransferIsUndoneOrChangesNothing() async throws {
            let directory = try TempDirectory()
            try await withVolume(in: directory) { volume in
                for (index, one) in Case.all.enumerated() {
                    let base = one.isOnAnotherVolume ? directory.url("disk") : volume
                    let from = base.appendingPathComponent("from \(index)")
                    let to = volume.appendingPathComponent("to \(index)")
                    try await check(one, from: from, to: to)
                }
            }
        }

        private func check(_ one: Case, from: URL, to: URL) async throws {
            for folder in [from, to] {
                try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            defer { for folder in [from, to] { try? unlockAll(in: folder) } }
            let source = try make(one.shape, in: from)
            if one.decision != nil {
                try Data("old".utf8).write(to: to.appendingPathComponent("Item"))
            }
            let before = (try tree(from), try tree(to))
            let runner = FileOperationRunner()
            let item = try await runner.item(at: FileItem.ID(source.path))
            let resolver = ScriptedResolver(one.decision ?? .stop)

            let result = try? await runner.transfer(
                [item], to: FileItem.ID(to.path), mode: one.mode, resolver: resolver)

            if let result {
                #expect(result.items.count == 1, "\(one)")
                let after = (try tree(from), try tree(to))
                #expect(after != before, "\(one)")
                let undone = try await runner.undo(result.undo)
                #expect(undone.failure == nil, "\(one)")
                #expect((try tree(from), try tree(to)) == before, "\(one) undone")
                let redone = try await runner.undo(undone.undo)
                #expect(redone.failure == nil, "\(one)")
                #expect((try tree(from), try tree(to)) == after, "\(one) redone")
            } else {
                #expect(one.mode == .move, "a copy always works: \(one)")
                #expect((try tree(from), try tree(to)) == before, "\(one) refused")
            }
        }

        /// A folder replaced by a locked file from inside it, which waits under a hidden name.
        @Test func replacesAFolderWithACopyOfTheLockedFileInIt() async throws {
            let directory = try TempDirectory()
            try await withVolume(in: directory) { volume in
                let outer = volume.appendingPathComponent("to/Item")
                try manager.createDirectory(at: outer, withIntermediateDirectories: true)
                let inner = try make(.lockedFile, in: outer)
                let to = volume.appendingPathComponent("to")
                defer { try? unlockAll(in: to) }
                let before = try tree(to)
                let runner = FileOperationRunner()

                let result = try await runner.transfer(
                    [try await runner.item(at: FileItem.ID(inner.path))], to: FileItem.ID(to.path),
                    mode: .copy, resolver: ScriptedResolver(.replace))
                #expect(try tree(to) == ["Item": "new locked"])
                try await runner.undo(result.undo)
                #expect(try tree(to) == before)
            }
        }

        /// An access list may protect a folder, as macOS does with Movies, or a file in it. That
        /// is seen before anything is copied or removed.
        @Test(arguments: ["Item", "Item/Inner", "Item/Inner/b"])
        func aProtectedItemIsRefusedBeforeItIsMoved(_ kept: String) async throws {
            let directory = try TempDirectory()
            try await withVolume(in: directory) { volume in
                let from = directory.url("disk")
                try manager.createDirectory(at: from, withIntermediateDirectories: true)
                let source = try make(.folder, in: from)
                let protected = from.appendingPathComponent(kept)
                // The right to empty the folder it is in would be enough.
                try ItemProtection.protect(protected)
                try ItemProtection.protectEntries(of: protected.deletingLastPathComponent())
                defer { ItemProtection.clear(from) }
                let numbers = try fileNumbers(from)
                let runner = FileOperationRunner()

                do {
                    try await runner.transfer(
                        [try await runner.item(at: FileItem.ID(source.path))],
                        to: FileItem.ID(volume.path), mode: .move, resolver: ScriptedResolver())
                    Issue.record("it was moved")
                } catch FileSystemError.notWritable(let stays) {
                    // Those beside it are kept in the folder as well.
                    let folder = URL(fileURLWithPath: stays.rawValue).deletingLastPathComponent()
                    let kept = protected.deletingLastPathComponent()
                    #expect(folder.lastPathComponent == kept.lastPathComponent)
                }
                #expect(try fileNumbers(from) == numbers, "the same files, not copies of them")
                let copy = volume.appendingPathComponent("Item").path
                #expect(!manager.fileExists(atPath: copy))
            }
        }

        /// A folder that takes no changes keeps only what is in it.
        @Test func anEmptyFolderThatMayNotChangeIsMoved() async throws {
            let directory = try TempDirectory()
            try await withVolume(in: directory) { volume in
                let empty = directory.url("disk/Item/Empty")
                try manager.createDirectory(at: empty, withIntermediateDirectories: true)
                try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: empty.path)
                let source = empty.deletingLastPathComponent()
                let runner = FileOperationRunner()
                try await runner.transfer(
                    [try await runner.item(at: FileItem.ID(source.path))],
                    to: FileItem.ID(volume.path), mode: .move, resolver: ScriptedResolver())
                #expect(!manager.fileExists(atPath: source.path))
            }
        }

        /// The number the disk gives each file, which a copy does not have.
        private func fileNumbers(_ folder: URL) throws -> [String: UInt64] {
            var numbers: [String: UInt64] = [:]
            for path in try manager.subpathsOfDirectory(atPath: folder.path) {
                let file = folder.appendingPathComponent(path).path
                numbers[path] =
                    try manager.attributesOfItem(atPath: file)[.systemFileNumber] as? UInt64
            }
            return numbers
        }
    }
#endif
