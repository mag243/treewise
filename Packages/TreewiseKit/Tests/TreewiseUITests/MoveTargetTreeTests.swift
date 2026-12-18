import Foundation
import Testing
import TreewiseCore
import TreewiseUI

/// The folders of Move to… and Copy to… as a tree in one sheet (ADR 0180): a tap chooses a
/// folder, an arrow opens it in place.
@MainActor
@Suite struct MoveTargetTreeTests {
    private static func folder(_ path: String) -> FileItem {
        FileItem(
            id: FileItem.ID(path), name: path.split(separator: "/").last.map(String.init) ?? path,
            kind: .folder, volume: VolumeID("test"))
    }

    /// The folders below each folder, by its path.
    private static let below: [String: [String]] = [
        "samples": ["samples/documents", "samples/work"],
        "samples/documents": ["samples/documents/invoices", "samples/documents/travel"],
        "samples/documents/invoices": ["samples/documents/invoices/energy"],
        "cloud": ["cloud/notes"],
    ]

    /// A tree over `below`, in which `slow` folders do not say whether they hold folders,
    /// `refused` folders may not be a target and `home` folders hold the items already.
    private func tree(
        slow: Set<String> = [], refused: Set<String> = [], home: Set<String> = []
    ) -> MoveTargetTree {
        MoveTargetTree(
            subfolders: { id in (Self.below[id.rawValue] ?? []).map(Self.folder) },
            presence: { id in
                if slow.contains(id.rawValue) { return .unknown }
                return Self.below[id.rawValue] == nil ? .absent : .present
            },
            allows: { !refused.contains($0.id.rawValue) && !home.contains($0.id.rawValue) },
            holds: { home.contains($0.id.rawValue) })
    }

    private func names(_ rows: [MoveTargetTree.Row]) -> [String] {
        rows.map { String(repeating: "  ", count: $0.depth) + $0.folder.name }
    }

    @Test func listsEachSectionsFolders() async {
        let tree = tree()
        await tree.show(
            recent: [Self.folder("samples/work")],
            favorites: [Self.folder("samples/documents/travel")],
            locations: [Self.folder("samples"), Self.folder("cloud")])
        #expect(names(tree.rows(in: .recent)) == ["work"])
        #expect(names(tree.rows(in: .favorites)) == ["travel"])
        #expect(names(tree.rows(in: .locations)) == ["samples", "cloud"])
    }

    @Test func aSingleLocationStartsOpen() async {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        #expect(names(tree.rows(in: .locations)) == ["samples", "  documents", "  work"])
    }

    @Test func anArrowOpensAFolderInPlace() async throws {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let documents = try #require(
            tree.rows(in: .locations).first { $0.folder.name == "documents" })
        await tree.toggle(documents)
        #expect(
            names(tree.rows(in: .locations))
                == ["samples", "  documents", "    invoices", "    travel", "  work"])
        #expect(tree.rows(in: .locations)[1].isOpen)
    }

    @Test func closingAFolderHidesEverythingBelowIt() async throws {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        try await tree.toggle(
            #require(tree.rows(in: .locations).first { $0.folder.name == "documents" }))
        try await tree.toggle(
            #require(tree.rows(in: .locations).first { $0.folder.name == "invoices" }))
        #expect(names(tree.rows(in: .locations)).contains("      energy"))

        try await tree.toggle(#require(tree.rows(in: .locations).first))
        #expect(names(tree.rows(in: .locations)) == ["samples"])
    }

    @Test func aFolderWithoutFoldersHasNoArrow() async throws {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let rows = tree.rows(in: .locations)
        #expect(try #require(rows.first { $0.folder.name == "documents" }).hasArrow)
        #expect(try !#require(rows.first { $0.folder.name == "work" }).hasArrow)
    }

    @Test func aFolderThatDoesNotSayKeepsItsArrowUntilItOpensEmpty() async throws {
        let tree = tree(slow: ["samples/work"])
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let work = try #require(tree.rows(in: .locations).first { $0.folder.name == "work" })
        #expect(work.hasArrow)
        await tree.toggle(work)
        #expect(
            try !#require(tree.rows(in: .locations).first { $0.folder.name == "work" }).hasArrow)
    }

    @Test func aTapChoosesAndASecondTapTakesTheChoiceAway() async throws {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let work = try #require(tree.rows(in: .locations).first { $0.folder.name == "work" })
        #expect(tree.chosen == nil)
        tree.choose(work)
        #expect(tree.chosen?.id == "samples/work")
        #expect(tree.isChosen(work))
        tree.choose(work)
        #expect(tree.chosen == nil)
    }

    @Test func aFolderTheItemsMayNotGoIntoIsNotChosen() async throws {
        let tree = tree(refused: ["samples/work"])
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let work = try #require(tree.rows(in: .locations).first { $0.folder.name == "work" })
        #expect(!work.isAllowed)
        tree.choose(work)
        #expect(tree.chosen == nil)
    }

    @Test func saysWhichFolderHoldsTheItemsAlready() async throws {
        let tree = tree(refused: ["samples/documents"], home: ["samples/work"])
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        let rows = tree.rows(in: .locations)
        let work = try #require(rows.first { $0.folder.name == "work" })
        let documents = try #require(rows.first { $0.folder.name == "documents" })
        #expect(work.holdsItems && !work.isAllowed)
        #expect(!documents.holdsItems && !documents.isAllowed)
        tree.choose(work)
        #expect(tree.chosen == nil)
    }

    @Test func aFolderInTwoSectionsIsTwoRowsChosenApart() async throws {
        let tree = tree()
        await tree.show(
            recent: [], favorites: [Self.folder("samples/work")],
            locations: [Self.folder("samples")])
        let favorite = try #require(tree.rows(in: .favorites).first)
        let inLocation = try #require(tree.rows(in: .locations).first { $0.folder.name == "work" })
        #expect(favorite.id != inLocation.id)
        tree.choose(favorite)
        #expect(tree.isChosen(favorite) && !tree.isChosen(inLocation))
    }

    @Test func closingAFolderAboveTheChosenOneTakesTheChoiceAway() async throws {
        let tree = tree()
        await tree.show(recent: [], favorites: [], locations: [Self.folder("samples")])
        try tree.choose(#require(tree.rows(in: .locations).first { $0.folder.name == "work" }))
        try await tree.toggle(#require(tree.rows(in: .locations).first))
        #expect(tree.chosen == nil)
    }
}
