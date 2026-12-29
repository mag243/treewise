import Testing
import TreewiseCore
import TreewiseUI

/// What Go to Folder lists while pieces of a name are typed (ADR 0205).
@MainActor
@Suite struct GoToFolderModelTests {
    /// Finds what it holds; a test with a gate lets it answer when it wants.
    private struct Finder: FolderFinding {
        var folders: [FileItem.ID] = []
        func folders(matching query: FolderQuery) async -> [FileItem.ID] {
            folders.filter {
                query.isSearched(in: String($0.rawValue.split(separator: "/").last ?? ""))
            }
        }
    }

    private static let recent: [FileItem.ID] = [
        "/Home/Customers/Acme", "/Home/2026/Invoices", "/Home/Downloads",
    ]
    private static let others: [FileItem.ID] = [
        "/Home/2025/Invoices", "/Home/2026/Invoices", "/Home/Projects/Acme launch",
    ]

    private func model(
        recent: [FileItem.ID] = Self.recent, others: [FileItem.ID] = Self.others,
        favorites: [FileItem.ID] = [], gone: Set<FileItem.ID> = [],
        shown: FileItem.ID = "/Home/Downloads"
    ) -> GoToFolderModel {
        GoToFolderModel(
            recent: recent, favorites: favorites, shown: shown, finder: Finder(folders: others),
            delay: .zero,
            home: "/Home", names: { $0.rawValue.split(separator: "/").map(String.init) },
            subfolders: { _ in [] },
            isFolder: { !gone.contains($0) && !$0.rawValue.hasPrefix("/not") })
    }

    private func ids(_ model: GoToFolderModel) -> [FileItem.ID] { model.rows.map(\.id) }

    @Test func beforeTypingTheRecentFoldersShowWithoutTheOneOpen() {
        let model = model()
        #expect(ids(model) == ["/Home/Customers/Acme", "/Home/2026/Invoices"])
        #expect(model.rows.allSatisfy { $0.group == .recent })
        #expect(model.marked == nil, "Return takes no folder by chance")
    }

    @Test func recentFoldersComeFirstThenTheOthersEachOnce() async {
        let model = model()
        model.text = "invoices"
        await model.settled()
        #expect(ids(model) == ["/Home/2026/Invoices", "/Home/2025/Invoices"])
        #expect(model.rows.map(\.group) == [.recent, .other])
        #expect(model.markedRow?.id == "/Home/2026/Invoices")
    }

    private struct EndlessFinder: FolderFinding {
        func folders(matching query: FolderQuery) async -> [FileItem.ID] { [] }
        func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> {
            AsyncStream { continuation in
                let task = Task {
                    try? await Task.sleep(for: .milliseconds(100))
                    continuation.yield(["/Home/2025/Invoices"])
                    try? await Task.sleep(for: .seconds(3))
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }

    @Test func returnTakesTheFirstMatchWhileTheSearchGoesOn() async {
        let model = GoToFolderModel(
            recent: [], favorites: [], shown: "/Home", finder: EndlessFinder(), delay: .zero,
            home: "/Home", names: { $0.rawValue.split(separator: "/").map(String.init) },
            subfolders: { _ in [] }, isFolder: { _ in true })
        model.text = "invoices"
        let clock = ContinuousClock()
        let took = await clock.measure { _ = await model.chosenRow() }
        #expect(took < .seconds(1))
    }

    @Test func everyPieceHasToFitTheOthersToo() async {
        let model = model(recent: [])
        model.text = "26 invoices"
        await model.settled()
        #expect(ids(model) == ["/Home/2026/Invoices"])
    }

    @Test func aRowSaysItsNameAndWhereItIs() throws {
        let row = try #require(model().rows.first)
        #expect(row.name == "Acme")
        #expect(row.above == ["Home", "Customers"])
    }

    @Test func theArrowsGoRoundAndAMarkStaysOnItsFolder() async {
        let model = model()
        model.text = "acme"
        #expect(model.marked == 0)
        await model.settled()
        #expect(model.rows.count == 2)
        model.moveMark(by: 1)
        #expect(model.markedRow?.id == "/Home/Projects/Acme launch")
        model.moveMark(by: 1)
        #expect(model.marked == 0)
        model.moveMark(by: -1)
        #expect(model.marked == 1)
    }

    @Test func anArrowMarksTheFirstRecentFolderBeforeTyping() {
        let model = model()
        model.moveMark(by: 1)
        #expect(model.markedRow?.id == "/Home/Customers/Acme")
    }

    @Test func nothingFoundIsSaidOnlyOnceTheSearchEnded() async {
        let model = model()
        model.text = "zzz"
        #expect(!model.foundNothing)
        await model.settled()
        #expect(model.foundNothing)
        #expect(model.markedRow == nil)
        model.text = ""
        #expect(!model.foundNothing)
    }

    @Test func aRecentFolderThatIsGoneIsLeftOut() async {
        let model = model(gone: ["/Home/Customers/Acme"])
        await model.leaveOutGone()
        #expect(ids(model) == ["/Home/2026/Invoices"])
    }

    @Test func favoritesFollowTheRecentFoldersBeforeTypingAndWhile() async {
        let model = model(favorites: ["/Home/Tax/Invoices", "/Home/2026/Invoices"])
        #expect(
            ids(model) == ["/Home/Customers/Acme", "/Home/2026/Invoices", "/Home/Tax/Invoices"])
        #expect(model.rows.last?.group == .favorite)
        model.text = "invoices"
        #expect(model.rows.map(\.group) == [.recent, .favorite], "at once")
        await model.settled()
        #expect(model.rows.map(\.group) == [.recent, .favorite, .other])
    }

    @Test func saysThatItIsStillLooking() async {
        let model = model()
        #expect(!model.isLooking)
        model.text = "invoices"
        #expect(model.isLooking)
        await model.settled()
        #expect(!model.isLooking)
        model.text = "acme"
        model.text = ""
        #expect(!model.isLooking)
    }

    /// Tells two folders one after the other, and more only when the test says so.
    private struct SlowFinder: FolderFinding {
        let answers: AsyncStream<[FileItem.ID]>
        func folders(matching query: FolderQuery) async -> [FileItem.ID] { [] }
        func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> { answers }
    }

    @Test func showsOtherFoldersWhileItIsStillLooking() async {
        let (answers, more) = AsyncStream<[FileItem.ID]>.makeStream()
        let model = GoToFolderModel(
            recent: [], shown: nil, finder: SlowFinder(answers: answers), delay: .zero,
            home: "/Home", names: { $0.rawValue.split(separator: "/").map(String.init) },
            subfolders: { _ in [] }, isFolder: { _ in true })
        model.text = "invoices"
        more.yield(["/Home/2025/Invoices"])
        while model.rows.isEmpty { await Task.yield() }
        #expect(model.isLooking)
        more.yield(["/Home/2025/Invoices", "/Home/2026/Invoices"])
        more.finish()
        await model.settled()
        #expect(ids(model) == ["/Home/2025/Invoices", "/Home/2026/Invoices"])
        #expect(!model.isLooking)
    }

    @Test func aPathShowsTheFolderItNames() async {
        let model = model()
        model.text = "~/Downloads"
        await model.settled()
        #expect(ids(model) == ["/Home/Downloads"])
        #expect(model.rows.map(\.group) == [.path])
        model.text = "/not/there"
        await model.settled()
        #expect(model.foundNothing)
    }

    @Test func manyRecentFoldersLeaveRoomForOthers() async {
        let recent = (1...20).map { FileItem.ID("/Home/\($0)/Invoices") }
        let model = model(
            recent: recent, others: (21...40).map { FileItem.ID("/Home/\($0)/Invoices") })
        #expect(model.rows.count == GoToFolderModel.mostRows)
        model.text = "invoices"
        await model.settled()
        #expect(model.rows.count == GoToFolderModel.mostRows)
        #expect(model.rows.filter { $0.group == .other }.count == GoToFolderModel.leastOthers)
    }
}
