import Testing
import TreewiseCore
import TreewiseTestSupport

/// A transfer that replaces the folder it takes an item from, and one that fails partway:
/// nothing is lost, and what was done can be undone.
@Suite struct TransferFailureTests {
    let fileSystem = ChangingFileSystem()

    private func names(in folder: FileItem.ID) async throws -> [String] {
        try await fileSystem.contents(of: folder).map(\.name).sorted()
    }

    /// `invoices/Invoices`, holding `inner`, and `beside` next to it.
    private func makeNested() async throws -> (inner: FileItem, beside: FileItem) {
        let inner = try await fileSystem.addFolder("Invoices", in: "invoices")
        _ = try await fileSystem.addFolder("Kept", in: inner.id)
        let beside = try await fileSystem.addFolder("Beside", in: "invoices")
        return (inner, beside)
    }

    @Test(arguments: [TransferMode.move, .copy])
    func replacesAFolderWithTheOneInside(mode: TransferMode) async throws {
        let (inner, _) = try await makeNested()
        let result = try await fileSystem.transfer(
            [inner], to: "documents", mode: mode, resolver: ScriptedResolver(.replace))
        let landed = try #require(result.items.first)
        #expect(landed.name == "Invoices")
        #expect(result.failure == nil)
        #expect(try await names(in: landed.id) == ["Kept"])
        #expect(try await names(in: "documents").filter { $0.hasPrefix(".") } == [])

        let redo = try await fileSystem.undo(result.undo)
        #expect(try await names(in: "invoices").contains("Invoices"))
        #expect(try await names(in: inner.id) == ["Kept"])
        #expect(try await names(in: "documents").filter { $0.hasPrefix(".") } == [])

        try await fileSystem.undo(redo.undo)
        #expect(try await names(in: "documents").filter { $0 == "Invoices" }.count == 1)
        #expect(!(try await names(in: "documents").contains { $0.hasPrefix(".") }))
    }

    @Test func movesTheOthersOutOfAFolderBeforeItIsReplaced() async throws {
        let (inner, beside) = try await makeNested()
        let result = try await fileSystem.transfer(
            [inner, beside], to: "documents", mode: .move, resolver: ScriptedResolver(.replace))
        #expect(result.failure == nil)
        #expect(result.items.map(\.name) == ["Invoices", "Beside"])
        #expect(result.handled == [inner.id, beside.id])
    }

    @Test func aReplacedItemComesBackWhenTheNewOneDoesNotArrive() async throws {
        let notes = try await fileSystem.item(at: "doc2")
        try await fileSystem.transfer(
            [notes], to: "projects", mode: .copy, resolver: ScriptedResolver())
        fileSystem.remove("doc2")
        await #expect(throws: FileSystemError.notFound("doc2")) {
            try await fileSystem.transfer(
                [notes], to: "projects", mode: .move, resolver: ScriptedResolver(.replace))
        }
        #expect(try await names(in: "projects").contains("Notes.md"))
        #expect(fileSystem.trashedIDs.isEmpty)
    }

    @Test func aFailurePartwayKeepsTheUndoOfWhatWasDone() async throws {
        let items = [
            try await fileSystem.item(at: "doc2"), try await fileSystem.item(at: "doc1"),
        ]
        fileSystem.remove("doc1")
        let result = try await fileSystem.transfer(
            items, to: "projects", mode: .move, resolver: ScriptedResolver())
        #expect(result.failure == .notFound("doc1"))
        #expect(result.handled == ["doc2"])
        try await fileSystem.undo(result.undo)
        #expect(try await fileSystem.item(at: "doc2").parentID == "documents")
    }

    @Test func trashingPartwayKeepsTheUndoOfWhatWentThere() async throws {
        let result = try await fileSystem.moveToTrash(["doc2", "gone"])
        #expect(result.failure == .notFound("gone"))
        #expect(result.handled == ["doc2"])
        try await fileSystem.undo(result.undo)
        #expect(try await names(in: "documents").contains("Notes.md"))
    }

    @Test func anUndoThatFailsPartwayCanBeRedone() async throws {
        let undone = try await fileSystem.undo(
            .sequence([
                .relocate([Relocation(item: "doc2", folder: "projects", name: "Notes.md")]),
                .trash(["gone"]),
            ]))
        #expect(undone.failure == .notFound("gone"))
        try await fileSystem.undo(undone.undo)
        #expect(try await fileSystem.item(at: "doc2").parentID == "documents")
    }

    @Test func stepsTogetherAreAllUndoneOrNone() async throws {
        await #expect(throws: FileSystemError.notFound("gone")) {
            try await fileSystem.undo(
                .together([
                    .relocate([Relocation(item: "doc2", folder: "projects", name: "Hidden")]),
                    .trash(["gone"]),
                ]))
        }
        #expect(try await fileSystem.item(at: "doc2").name == "Notes.md")
    }
}
