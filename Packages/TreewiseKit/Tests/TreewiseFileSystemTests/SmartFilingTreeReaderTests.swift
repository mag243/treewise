import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// Finding the documents below a folder the user pointed at (ADR 0186).
@Suite struct SmartFilingTreeReaderTests {
    private let root: TempDirectory
    private let reader = SmartFilingTreeReader(
        fileSystem: LocalFileSystem(), contentTypes: SmartFilingTreeReaderTests.types)
    private static let types: Set<String> = [
        "com.adobe.pdf", "public.plain-text", "net.daringfireball.markdown",
    ]

    init() throws { root = try TempDirectory() }

    private func makeFile(_ path: String) throws {
        try root.makeFolder((path as NSString).deletingLastPathComponent)
        try root.makeFile(path)
    }

    private func tree() async throws -> SmartFilingTree {
        try await reader.tree(below: FileItem.ID(root.url.path))
    }

    @Test func findsTheDocumentsInEveryFolder() async throws {
        try makeFile("loose.pdf")
        try makeFile("2025/Tax/return.PDF")
        try makeFile("2025/Tax/note.txt")
        try makeFile("2025/Tax/read.md")
        try root.makeFolder("Empty")
        let tree = try await tree()
        #expect(Set(tree.folders) == [[], ["2025"], ["2025", "Tax"], ["Empty"]])
        #expect(
            Set(tree.files.map { $0.folders + [$0.name] }) == [
                ["loose.pdf"], ["2025", "Tax", "return.PDF"], ["2025", "Tax", "note.txt"],
                ["2025", "Tax", "read.md"],
            ])
        #expect(Set(tree.files.map(\.key)).count == 4)
        #expect(tree.unreadable.isEmpty)
    }

    /// Source code, tables and logs are plain text to macOS and no documents to filing
    /// (ADR 0185).
    @Test func countsOtherTypesAndReadsThemNot() async throws {
        for name in ["a.docx", "b.DOCX", "data.csv", "app.log", "main.swift", "none"] {
            try makeFile("Work/\(name)")
        }
        let tree = try await tree()
        #expect(tree.files.isEmpty)
        #expect(
            tree.otherTypes == [
                ["Work"]: ["docx": 2, "csv": 1, "log": 1, "swift": 1, "": 1]
            ])
    }

    @Test func passesHiddenItemsBy() async throws {
        try makeFile(".hidden.pdf")
        try makeFile(".git/object.txt")
        let tree = try await tree()
        #expect(tree.files.isEmpty)
        #expect(tree.folders == [[]])
    }

    @Test func aFileKeepsItsKeyWhenItIsMoved() async throws {
        try makeFile("A/deed.pdf")
        try root.makeFolder("B")
        let before = try await tree()
        try FileManager.default.moveItem(
            at: root.url("A/deed.pdf"), to: root.url("B/sale.pdf"))
        let after = try await tree()
        #expect(before.files.map(\.key) == after.files.map(\.key))
        #expect(after.files.map(\.folders) == [["B"]])
    }

    @Test func aFolderThatCannotBeReadIsSaidSo() async throws {
        let closed = try root.makeFolder("Closed")
        try makeFile("open.pdf")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: closed.path)
        }
        let tree = try await tree()
        #expect(tree.unreadable == [["Closed"]])
        #expect(tree.files.count == 1)
    }

    @Test func aFolderThatIsNotThereThrows() async {
        await #expect(throws: (any Error).self) {
            try await reader.tree(below: FileItem.ID(root.url("gone").path))
        }
    }
}
