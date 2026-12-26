import Foundation
import Testing
import TreewiseCore
import TreewiseUI

/// Paths typed in Go to Folder and the address bar, and the folders in the one shown
/// (ADR 0208).
@MainActor
@Suite struct GoToFolderPathTests {
    private struct Finder: FolderFinding {
        func folders(matching query: FolderQuery) async -> [FileItem.ID] {
            ["/Home/Dev/app/Tests", "/Home/Dev/modules/Tests", "/Home/Old/Tests"].filter {
                query.isSearched(in: String($0.rawValue.split(separator: "/").last ?? ""))
            }
        }
    }

    private static let folders = [
        "/", "/Home", "/Home/Dev", "/Home/Dev/app", "/Home/Dev/app/Sources",
        "/Home/Dev/app/Tests", "/Home/Dev/app/Tools", "/Home/Dev/app-old", "/Home/Dev/modules",
        "/Home/Dev/modules/Tests",
    ]

    private static func item(_ path: String) -> FileItem {
        FileItem(
            id: FileItem.ID(path), name: (path as NSString).lastPathComponent, kind: .folder,
            volume: "main")
    }

    private func model(shown: FileItem.ID = "/Home/Dev/app", recent: [FileItem.ID] = [])
        -> GoToFolderModel
    {
        GoToFolderModel(
            recent: recent, shown: shown, finder: Finder(), delay: .zero, home: "/Home",
            names: { $0.rawValue.split(separator: "/").map(String.init) },
            subfolders: { folder in
                Self.folders.filter {
                    $0 != "/" && ($0 as NSString).deletingLastPathComponent == folder.rawValue
                }.map(Self.item)
            },
            isFolder: { Self.folders.contains($0.rawValue) })
    }

    private func typed(_ text: String, in model: GoToFolderModel) async -> [String] {
        model.text = text
        await model.settled()
        return model.rows.map(\.id.rawValue)
    }

    @Test(arguments: [
        ("../modules", ["/Home/Dev/modules", "/Home/Dev/modules/Tests"]),
        ("..", ["/Home/Dev", "/Home/Dev/app", "/Home/Dev/app-old", "/Home/Dev/modules"]),
        ("Sources/", ["/Home/Dev/app/Sources"]),
        ("~/Dev/MOD", ["/Home/Dev/modules"]),
        ("/Home/", ["/Home", "/Home/Dev"]),
        ("./T", ["/Home/Dev/app/Tests", "/Home/Dev/app/Tools"]),
    ])
    func aPathGivesItsFolderThenThoseInItOrThoseThatCompleteIt(
        text: String, expected: [String]
    ) async {
        #expect(await typed(text, in: model()) == expected)
    }

    @Test func aWholeNameInAnyCaseGivesItsFolderAndThoseInIt() async {
        let model = model()
        #expect(
            await typed("~/Dev/APP", in: model) == [
                "/Home/Dev/app", "/Home/Dev/app/Sources", "/Home/Dev/app/Tests",
                "/Home/Dev/app/Tools",
            ])
        #expect(
            model.rows.map(\.group) == [
                .path, .inside("app"), .inside("app"), .inside("app"),
            ])
        #expect(model.markedRow?.id == "/Home/Dev/app")
    }

    @Test func tabFillsInTheMarkedFolderAsThePathWasTyped() async {
        let model = model()
        _ = await typed("../mod", in: model)
        #expect(model.fillInMarked())
        #expect(model.text == "../modules/")
        await model.settled()
        model.moveMark(by: 1)
        #expect(model.fillInMarked())
        #expect(model.text == "../modules/Tests/")
        _ = await typed("..", in: model)
        #expect(model.fillInMarked())
        #expect(model.text == "../")
        await model.settled()
        #expect(!model.fillInMarked(), "the folder is filled in already")
    }

    @Test func tabFillsInNothingForANameSearchedFor() async {
        let model = model()
        _ = await typed("tests", in: model)
        #expect(!model.fillInMarked())
        #expect(model.text == "tests")
    }

    @Test func aPathToNothingIsSaid() async {
        let model = model()
        #expect(await typed("../nowhere", in: model) == [])
        #expect(model.foundNothing)
    }

    @Test func foldersInTheOneShownComeFirstEachOnce() async {
        let model = model(recent: ["/Home/Dev/modules/Tests"])
        await model.prepare()
        #expect(
            await typed("tests", in: model) == [
                "/Home/Dev/app/Tests", "/Home/Dev/modules/Tests", "/Home/Old/Tests",
            ])
        #expect(model.rows.map(\.group) == [.here, .recent, .other])
        #expect(model.markedRow?.id == "/Home/Dev/app/Tests")
    }

    @Test func aFolderInTheOneShownNeedsItsOwnNameToFit() async {
        let model = model()
        await model.prepare()
        #expect(await typed("dev", in: model).isEmpty)
    }

    @Test func anotherFolderShownIsWhereARelativePathStarts() async {
        let model = model()
        model.shown = "/Home/Dev/modules"
        await model.prepare()
        #expect(await typed("Tests/", in: model) == ["/Home/Dev/modules/Tests"])
        #expect(await typed("tests", in: model).first == "/Home/Dev/modules/Tests")
    }

    @Test func returnRightAfterTypingWaitsForThePath() async {
        let model = model()
        model.text = "../modules"
        #expect(model.markedRow == nil)
        #expect(await model.chosenRow()?.id == "/Home/Dev/modules")
    }
}
