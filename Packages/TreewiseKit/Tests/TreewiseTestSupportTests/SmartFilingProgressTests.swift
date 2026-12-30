import Synchronization
import Testing
import TreewiseCore
import TreewiseTestSupport

/// Filing to another volume says how much of all there is to copy is done.
@Suite struct SmartFilingProgressTests {
    private let fileSystem = ChangingFileSystem(Fixture.standard)

    private func progress(of files: [FileItem.ID], to root: FileItem.ID) async throws
        -> [OperationProgress]
    {
        var moves: [SmartFilingMove] = []
        for file in files {
            let item = try await fileSystem.item(at: file)
            moves.append(SmartFilingMove(item: item, root: root, path: [], name: item.name))
        }
        let seen = Mutex<[OperationProgress]>([])
        let outcome = await fileSystem.file(
            moves, resolver: ScriptedResolver(),
            progress: { progress in seen.withLock { $0.append(progress) } })
        #expect(outcome.failure == nil)
        return seen.withLock { $0 }
    }

    /// Budget 2026.xlsx is 84,000 bytes and Notes.md 6,100 (`Fixture.standard`).
    @Test func countsTheFilesTogether() async throws {
        let seen = try await progress(of: ["doc1", "doc2"], to: "usb")
        #expect(seen.first == OperationProgress(completedBytes: 0, totalBytes: 90_100))
        #expect(
            seen.contains(
                OperationProgress(
                    completedBytes: 84_000, totalBytes: 90_100, currentName: "Notes.md")))
        #expect(seen.last == OperationProgress(completedBytes: 90_100, totalBytes: 90_100))
    }

    @Test func aMoveWithinTheVolumeCopiesNothing() async throws {
        let seen = try await progress(of: ["doc2"], to: "projects")
        #expect(seen.allSatisfy { $0.totalBytes == 0 })
    }

    /// The file replaced is back when the one in its place does not arrive.
    @Test func aFailedReplacePutsTheFileBack() async throws {
        let notes = try await fileSystem.item(at: "doc2")
        let taken = try await fileSystem.copy(notes, into: "projects", as: "Notes.md")
        fileSystem.refuse(["doc2"])
        let outcome = await fileSystem.file(
            [SmartFilingMove(item: notes, root: "projects", path: [], name: "Notes.md")],
            resolver: ScriptedResolver(.replace))
        #expect(outcome.failure == .notWritable("doc2"))
        #expect(try await fileSystem.contents(of: "projects").contains { $0.id == taken.id })
        #expect(fileSystem.trashedIDs.isEmpty)
        #expect(outcome.result.undo.isEmpty)
    }
}
