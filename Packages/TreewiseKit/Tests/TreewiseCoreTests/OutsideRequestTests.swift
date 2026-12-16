import Testing

@testable import TreewiseCore

/// What Treewise shows for the items another app asks it to open (ADR 0177).
@Suite struct OutsideRequestTests {
    private static let disk = VolumeID("disk")

    private static func folder(_ id: String) -> FileItem {
        FileItem(id: FileItem.ID(id), name: id, kind: .folder, parentID: "/", volume: disk)
    }

    private static func file(_ id: String, in parent: String) -> FileItem {
        FileItem(
            id: FileItem.ID(id), name: id, kind: .file, parentID: FileItem.ID(parent), volume: disk)
    }

    private static func asked(_ file: FileItem) -> OutsideRequest.Asked {
        OutsideRequest.Asked(item: file, parent: file.parentID.map { folder($0.rawValue) })
    }

    @Test func showsAFileSelectedInItsFolder() {
        let shown = OutsideRequest.showings(for: [Self.asked(Self.file("/d/a.txt", in: "/d"))])
        #expect(shown == [.init(folder: "/d", selection: ["/d/a.txt"])])
    }

    @Test func showsTheFilesOfOneFolderTogether() {
        let shown = OutsideRequest.showings(for: [
            Self.asked(Self.file("/d/a.txt", in: "/d")),
            Self.asked(Self.file("/e/c.txt", in: "/e")),
            Self.asked(Self.file("/d/b.txt", in: "/d")),
        ])
        #expect(
            shown == [
                .init(folder: "/d", selection: ["/d/a.txt", "/d/b.txt"]),
                .init(folder: "/e", selection: ["/e/c.txt"]),
            ])
    }

    @Test func opensAFolderItself() {
        let shown = OutsideRequest.showings(for: [.init(item: Self.folder("/d"), parent: nil)])
        #expect(shown == [.init(folder: "/d", selection: [])])
    }

    @Test func showsAnArchiveAsAFileInItsFolder() {
        let shown = OutsideRequest.showings(for: [Self.asked(Self.file("/d/a.zip", in: "/d"))])
        #expect(shown == [.init(folder: "/d", selection: ["/d/a.zip"])])
    }

    @Test func aFolderAskedWithAFileInItIsShownOnce() {
        let shown = OutsideRequest.showings(for: [
            .init(item: Self.folder("/d"), parent: nil),
            Self.asked(Self.file("/d/a.txt", in: "/d")),
        ])
        #expect(shown == [.init(folder: "/d", selection: ["/d/a.txt"])])
    }

    @Test func showsTheFolderOfAFileThatIsGone() {
        let shown = OutsideRequest.showings(for: [.init(item: nil, parent: Self.folder("/d"))])
        #expect(shown == [.init(folder: "/d", selection: [])])
    }

    @Test func showsNothingForWhatIsGoneWithItsFolder() {
        #expect(OutsideRequest.showings(for: [.init(item: nil, parent: nil)]).isEmpty)
    }

    @Test func showsNothingForAFileWhoseFolderCannotBeShown() {
        let file = Self.file("/d/a.txt", in: "/d")
        #expect(OutsideRequest.showings(for: [.init(item: file, parent: nil)]).isEmpty)
    }
}
