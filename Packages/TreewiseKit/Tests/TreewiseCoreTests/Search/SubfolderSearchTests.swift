import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

/// The walk through the folders below one (ADR 0202).
@Suite struct SubfolderSearchTests {
    private static func item(
        _ id: String, in parent: String?, _ kind: ItemKind = .file, isHidden: Bool = false
    ) -> FileItem {
        FileItem(
            id: FileItem.ID(id), name: id, kind: kind, parentID: parent.map { FileItem.ID($0) },
            volume: "disk", isHidden: isHidden)
    }

    private let fileSystem = InMemoryFileSystem([
        item("disk", in: nil, .volume), item("a0", in: "disk"),
        item("top", in: "disk", .folder), item("a1", in: "top"), item("b", in: "top"),
        item("sub", in: "top", .folder), item("a2", in: "sub"),
        item("deep", in: "sub", .folder), item("a3", in: "deep"),
        item("a.app", in: "top", .package), item("a4", in: "a.app"),
        item("usb", in: "top", .volume), item("a5", in: "usb"),
        item(".hidden", in: "top", .folder, isHidden: true), item("a6", in: ".hidden"),
    ])

    private func search(
        _ text: String, below folder: FileItem.ID = "top", includesHidden: Bool = false,
        most: Int = SubfolderSearch.mostResults
    ) async -> (names: [String], isCutShort: Bool) {
        let matcher = SearchMatcher(
            SearchCriteria(text: text), now: .distantPast, calendar: .current)
        var names: [String] = []
        var isCutShort = false
        let search = SubfolderSearch(fileSystem: fileSystem, interval: .zero, most: most)
        for await found in search.results(
            below: folder, matching: matcher, includesHidden: includesHidden)
        {
            names += found.items.map(\.name)
            isCutShort = found.isCutShort
        }
        return (names, isCutShort)
    }

    @Test func findsWhatIsBelowNearestFirst() async {
        #expect(await search("a?").names == ["a1", "a2", "a3"])
    }

    @Test func doesNotGoIntoPackagesOrOtherVolumes() async {
        let names = await search("a").names
        #expect(names.contains("a.app"))
        #expect(!names.contains("a4"))
        #expect(!names.contains("a5"))
    }

    @Test func goesIntoHiddenFoldersOnlyWhenAsked() async {
        #expect(await search("a6").names.isEmpty)
        #expect(await search("a6", includesHidden: true).names == ["a6"])
    }

    @Test func fromThisMacItGoesIntoTheVolumes() async {
        #expect(await search("a0", below: .computer).names == ["a0"])
    }

    @Test func stopsAtTheMostItShows() async {
        let found = await search("a?", most: 2)
        #expect(found.names == ["a1", "a2"])
        #expect(found.isCutShort)
        #expect(await !search("a?", most: 3).isCutShort)
    }

    @Test func aFolderThatCannotBeReadIsPassedOver() async {
        #expect(await search("a", below: "gone").names.isEmpty)
    }
}
