import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem

/// The file that keeps the list of a cloud location (ADR 0218).
@Suite struct CatalogFileTests {
    private let directory: TempDirectory
    private let root: FileItem.ID

    init() throws {
        directory = try TempDirectory()
        root = FileItem.ID(directory.url("drive").standardizedFileURL.path)
        try FileManager.default.createDirectory(
            at: directory.url("drive/Invoices"), withIntermediateDirectories: true)
        try directory.makeFile("drive/Invoices/August.pdf", contents: "paid")
        try directory.makeFile("drive/.hidden", contents: "")
    }

    private var lists: URL { directory.url("lists") }

    private func record() async throws -> CatalogRecord {
        let disk = LocalFileSystem()
        var folders: [CatalogRecord.Folder] = []
        for id in [root, FileItem.ID(root.rawValue + "/Invoices")] {
            folders.append(
                CatalogRecord.Folder(
                    id: id, readAt: Date(timeIntervalSinceReferenceDate: 5),
                    items: try await disk.contentsOnOwnThread(of: id)))
        }
        return CatalogRecord(root: root, folders: folders)
    }

    @Test func givesBackWhatItKept() async throws {
        let record = try await record()
        await CatalogFile(root: root, in: lists).write(record)
        #expect(await CatalogFile(root: root, in: lists).read() == record)
    }

    @Test func emptiesTheListOfOneLocation() async throws {
        let (gone, kept) = (
            CatalogFile(root: root, in: lists), CatalogFile(root: "/other", in: lists)
        )
        let record = try await record()
        await gone.write(record)
        await kept.write(CatalogRecord(root: "/other", folders: [], hasStarted: true))
        gone.empty()
        #expect(await gone.read() == nil)
        #expect(await kept.read() != nil)
        CatalogFile(root: "/never", in: lists).empty()
        #expect(try FileManager.default.contentsOfDirectory(atPath: lists.path).count == 2)
    }

    @Test func givesNothingForAnotherLocationOrABrokenFile() async throws {
        let file = CatalogFile(root: root, in: lists)
        #expect(await file.read() == nil)
        await file.write(try await record())
        #expect(await CatalogFile(root: "/other", in: lists).read() == nil)
        try Data("no list".utf8).write(to: file.file)
        #expect(await file.read() == nil)
    }

    @Test func theListOfALocationThatWentIsEmptied() async throws {
        let (stays, goes) = (
            CatalogFile(root: root, in: lists), CatalogFile(root: "/other", in: lists)
        )
        await stays.write(try await record())
        await goes.write(CatalogRecord(root: "/other", folders: []))
        CatalogFile.emptyAll(in: lists, except: [root])
        #expect(await stays.read() != nil)
        #expect(try Data(contentsOf: goes.file).isEmpty)
    }
}
