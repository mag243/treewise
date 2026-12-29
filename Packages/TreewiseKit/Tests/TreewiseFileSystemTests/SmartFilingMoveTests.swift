import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// Smart Filing files: each to its folder under its name, as one step for Undo (ADR 0185).
@Suite struct SmartFilingMoveTests {
    private let root: TempDirectory
    private let runner: FileOperationRunner

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("In")
        try root.makeFolder("Administration/2025/Salary")
        runner = root.runner
    }

    private func move(_ file: String, to path: [String], as name: String) async throws
        -> SmartFilingMove
    {
        if !FileManager.default.fileExists(atPath: root.url("In/\(file)").path) {
            try root.makeFile("In/\(file)", contents: file)
        }
        return SmartFilingMove(
            item: try await runner.item(at: FileItem.ID(root.path + "/In/\(file)")),
            root: FileItem.ID(root.path + "/Administration"), path: path, name: name)
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.url(path).path)
    }

    @Test func movesAFileToItsFolderUnderItsName() async throws {
        let move = try await move("scan.pdf", to: ["2025", "Salary"], as: "Payslip.pdf")
        let filed = await runner.file([move], resolver: ScriptedResolver())
        #expect(filed.failure == nil)
        #expect(exists("Administration/2025/Salary/Payslip.pdf"))
        #expect(!exists("In/scan.pdf"))
        _ = try await runner.undo(filed.result.undo)
        #expect(exists("In/scan.pdf"))
        #expect(!exists("Administration/2025/Salary/Payslip.pdf"))
    }

    @Test func undoTakesBackAllThatWasFiledTogether() async throws {
        let moves = [
            try await move("a.pdf", to: ["2025", "Salary"], as: "A.pdf"),
            try await move("b.pdf", to: [], as: "B.pdf"),
        ]
        let filed = await runner.file(moves, resolver: ScriptedResolver())
        #expect(exists("Administration/B.pdf"))
        let undone = try await runner.undo(filed.result.undo)
        #expect(exists("In/a.pdf"))
        #expect(exists("In/b.pdf"))
        _ = try await runner.undo(undone.undo)
        #expect(exists("Administration/2025/Salary/A.pdf"))
    }

    /// Only the folder the file needs is made, with those above it; Undo takes it away again.
    @Test(.enabled(if: TrashAvailability.inTemporaryDirectory, "needs a Trash"))
    func makesTheFolderThatIsMissing() async throws {
        let moves = [
            try await move("a.pdf", to: ["2026", "Salary"], as: "a.pdf"),
            try await move("b.pdf", to: ["2026", "Salary"], as: "b.pdf"),
        ]
        let filed = await runner.file(moves, resolver: ScriptedResolver())
        #expect(exists("Administration/2026/Salary/a.pdf"))
        #expect(exists("Administration/2026/Salary/b.pdf"))
        _ = try await runner.undo(filed.result.undo)
        #expect(!exists("Administration/2026"))
        #expect(exists("In/a.pdf"))
        #expect(exists("In/b.pdf"))
    }

    @Test func aFolderIsFoundWhateverItsCase() async throws {
        let move = try await move("a.pdf", to: ["2025", "salary"], as: "a.pdf")
        _ = await runner.file([move], resolver: ScriptedResolver())
        #expect(
            try FileManager.default.contentsOfDirectory(
                atPath: root.url("Administration/2025").path) == ["Salary"])
    }

    @Test func aNameThatIsTakenIsAskedAbout() async throws {
        try root.makeFile("Administration/2025/Salary/a.pdf", contents: "there")
        let move = try await move("a.pdf", to: ["2025", "Salary"], as: "a.pdf")
        let stopped = await runner.file([move], resolver: ScriptedResolver(.stop))
        #expect(stopped.result.stopped)
        #expect(exists("In/a.pdf"))
        _ = await runner.file([move], resolver: ScriptedResolver(.keepBoth))
        #expect(exists("Administration/2025/Salary/a copy.pdf"))
    }

    /// What was filed before a failure stays filed, and Undo takes it back.
    @Test func aFileThatIsGoneLeavesTheOthersUndoable() async throws {
        let moves = [
            try await move("a.pdf", to: ["2025", "Salary"], as: "a.pdf"),
            try await move("b.pdf", to: ["2025", "Salary"], as: "b.pdf"),
        ]
        try FileManager.default.moveItem(at: root.url("In/b.pdf"), to: root.url("b.pdf"))
        let filed = await runner.file(moves, resolver: ScriptedResolver())
        #expect(filed.failure != nil)
        #expect(filed.result.items.count == 1)
        _ = try await runner.undo(filed.result.undo)
        #expect(exists("In/a.pdf"))
    }

    @Test func aNameNoFileCanHaveIsRefused() async throws {
        let move = try await move("a.pdf", to: ["2025", "Salary"], as: "a/b.pdf")
        let filed = await runner.file([move], resolver: ScriptedResolver())
        #expect(filed.failure == .invalidName("a/b.pdf"))
        #expect(exists("In/a.pdf"))
    }
}
