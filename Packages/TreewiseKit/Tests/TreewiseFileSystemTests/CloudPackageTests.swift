import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// Packages in a cloud folder, known by their names alone: asking the system about one makes
/// a provider fetch it, and left a copy each time (ADR 0219).
@Suite struct CloudPackageTests {
    private static let cloud = "home/Library/CloudStorage/Dropbox/Apps"
    private static let local = "home/Apps"

    private let directory: TempDirectory
    private let fileSystem: LocalFileSystem

    init() throws {
        directory = try TempDirectory()
        fileSystem = LocalFileSystem(
            locations: .init(
                home: directory.url("home"), applications: directory.url("Applications"),
                mountedVolumes: { [] }))
    }

    /// The item `name` made as a folder in `place`, as a listing and as a reading of it give it.
    private func readings(
        of name: String, in place: String, marked: Bool = false
    ) async throws -> [FileItem] {
        var url = try directory.makeFolder("\(place)/\(name)")
        if marked {
            var values = URLResourceValues()
            values.isPackage = true
            try url.setResourceValues(values)
        }
        let id = FileItem.ID(url.standardizedFileURL.path)
        let folder = FileItem.ID(url.deletingLastPathComponent().standardizedFileURL.path)
        let listed = try await fileSystem.contents(of: folder).first { $0.id == id }
        return [try #require(listed), try fileSystem.currentItem(at: id)]
    }

    @Test(arguments: ["Demo.app", "Demo.PKG", "Demo.rtfd"])
    func aKnownExtensionMakesAPackage(name: String) async throws {
        for item in try await readings(of: name, in: Self.cloud) {
            #expect(item.kind == .package)
        }
    }

    @Test(arguments: ["Demo.app", "Demo.pkg"])
    func itsKindReadsAsOutsideTheCloud(name: String) async throws {
        let local = try await readings(of: name, in: Self.local).map(\.kindDescription)
        let cloud = try await readings(of: name, in: Self.cloud).map(\.kindDescription)
        #expect(cloud == local)
    }

    @Test(arguments: ["Photos", "Version 1.2", "example.com"])
    func anotherFolderIsAFolder(name: String) async throws {
        for item in try await readings(of: name, in: Self.cloud) {
            #expect(item.kind == .folder)
            #expect(item.kindDescription == nil, "Treewise's own word")
        }
    }

    #if os(macOS)
        /// Only the system knows of this mark, so it shows that the system is not asked.
        @Test func theSystemIsNotAsked() async throws {
            let cloud = try await readings(of: "Marked", in: Self.cloud, marked: true)
            #expect(cloud.map(\.kind) == [.folder, .folder])
            let local = try await readings(of: "Marked", in: Self.local, marked: true)
            #expect(local.map(\.kind) == [.package, .package])
        }
    #endif

    @Test func aFileKeepsItsKind() async throws {
        let folder = try directory.makeFolder(Self.cloud)
        let file = folder.appendingPathComponent("Notes.txt")
        try Data("a".utf8).write(to: file)
        let item = try fileSystem.currentItem(at: FileItem.ID(file.standardizedFileURL.path))
        #expect(item.kind == .file)
        #expect(item.kindDescription?.isEmpty == false)
    }
}
