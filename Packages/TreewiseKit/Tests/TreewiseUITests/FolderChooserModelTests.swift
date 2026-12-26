import Testing
import TreewiseCore
import TreewiseUI

/// A few folders by their paths, for the window that chooses one.
private struct Folders: FileSystemProviding {
    static let paths = [
        "/Home", "/Home/Customers", "/Home/Customers/Acme", "/Home/Downloads",
        "/Home/Downloads/Club papers", "/Home/Downloads/Club papers/Minutes",
        "/Home/Downloads/.hidden", "/Home/Downloads/Scan 1.pdf", "/Home/Downloads/Scan 2.pdf",
    ]

    static func item(_ path: String) -> FileItem {
        let parts = path.split(separator: "/")
        let name = String(parts.last ?? "")
        return FileItem(
            id: FileItem.ID(path), name: name, kind: name.hasSuffix(".pdf") ? .file : .folder,
            parentID: parts.count > 1
                ? FileItem.ID("/" + parts.dropLast().joined(separator: "/")) : nil,
            volume: "disk", isHidden: name.hasPrefix("."))
    }

    func item(at id: FileItem.ID) async throws -> FileItem {
        guard Self.paths.contains(id.rawValue) else { throw FileSystemError.notFound(id) }
        return Self.item(id.rawValue)
    }

    func contents(of folder: FileItem.ID) async throws -> [FileItem] {
        _ = try await item(at: folder)
        return Self.paths.map(Self.item).filter { $0.parentID == folder }
    }

    func locations() async throws -> [FileItem] { [Self.item("/Home")] }
    func favorites() async throws -> [FileItem] { [Self.item("/Home/Downloads")] }
    func availableCapacity(of folder: FileItem.ID) async throws -> Int64? { nil }
}

private struct NoFolders: FolderFinding {
    func folders(matching query: FolderQuery) async -> [FileItem.ID] { [] }
}

/// The window that chooses a folder, and for Move to and Copy to what goes along (ADR 0204).
@MainActor
@Suite struct FolderChooserModelTests {
    private static let downloads: FileItem.ID = "/Home/Downloads"
    private static let scan: FileItem.ID = "/Home/Downloads/Scan 1.pdf"
    private static let papers: FileItem.ID = "/Home/Downloads/Club papers"
    private static let acme: FileItem.ID = "/Home/Customers/Acme"

    private func chooser(
        _ mode: TransferMode? = .move, checked: Set<FileItem.ID> = [Self.scan]
    ) async -> FolderChooserModel {
        let names: (FileItem.ID) -> [String] = {
            $0.rawValue.split(separator: "/").map(String.init)
        }
        let field = GoToFolderModel(
            recent: [Self.acme], shown: Self.downloads, finder: NoFolders(), delay: .zero,
            home: "/Home", names: names, subfolders: { _ in [] }, isFolder: { _ in true })
        let sending = mode.map { mode in
            FolderChooserModel.Sending(
                mode: mode, from: Self.downloads,
                items: Folders.paths.map(Folders.item).filter {
                    $0.parentID == Self.downloads && !$0.isHidden
                }, checked: checked)
        }
        let model = FolderChooserModel(
            startingAt: Self.downloads, sending: sending, field: field, fileSystem: Folders(),
            showsHiddenFiles: false)
        await model.start()
        return model
    }

    /// A relative path typed in the field starts in the folder the list shows (ADR 0208).
    @Test func theFieldStartsPathsInTheFolderShown() async {
        let model = await chooser()
        await model.show("/Home/Customers")
        #expect(model.field.shown == "/Home/Customers")
    }

    @Test func itOpensInTheFolderShownWithOnlyItsFolders() async {
        let model = await chooser()
        #expect(model.shown == Self.downloads)
        #expect(model.folders.map(\.name) == ["Club papers"])
        #expect(model.target == Self.downloads)
    }

    @Test func whereTheyAreAlreadyTheyCannotMoveButCanBeCopied() async {
        #expect(await chooser(.move).problem == .alreadyThere)
        #expect(await chooser(.copy).problem == nil)
        #expect(await chooser(nil).problem == nil)
    }

    @Test func aFolderSelectedIsTheTargetAndGoingInShowsItsFolders() async {
        let model = await chooser()
        model.select(Self.papers)
        #expect(model.target == Self.papers)
        #expect(model.canChoose)
        await model.show(Self.papers)
        #expect(model.folders.map(\.name) == ["Minutes"])
        #expect(model.target == Self.papers, "the folder shown")
    }

    @Test func aFolderCannotGoIntoItselfOrWhatIsInIt() async {
        let model = await chooser(checked: [Self.papers])
        #expect(model.isDimmed(Self.papers))
        model.select(Self.papers)
        #expect(model.target == Self.downloads, "a dimmed folder is not selected")
        await model.show(Self.papers)
        #expect(model.problem == .intoItself)
        model.setChecked(Self.papers, false)
        model.setChecked(Self.scan, true)
        #expect(model.problem == nil)
    }

    @Test func moreOrLessCanBeCheckedOrAll() async {
        let model = await chooser()
        #expect(model.checkedItems.map(\.name) == ["Scan 1.pdf"])
        model.setChecked(Self.papers, true)
        #expect(model.checkedItems.map(\.name) == ["Club papers", "Scan 1.pdf"])
        model.setAllChecked(true)
        #expect(model.checkedItems.count == 3)
        model.setAllChecked(false)
        #expect(model.problem == .nothingChecked)
        #expect(!model.canChoose)
    }

    @Test func aFolderMarkedInTheFieldGoesBeforeTheList() async {
        let model = await chooser()
        model.select(Self.papers)
        model.openField()
        #expect(model.target == Self.papers, "nothing is marked before typing")
        model.field.text = "acme"
        #expect(model.target == Self.acme)
        model.closeField()
        #expect(model.target == Self.papers)
        #expect(model.field.text.isEmpty)
    }

    @Test func whatFitsNoFolderChoosesNone() async {
        let model = await chooser(nil)
        model.openField()
        model.field.text = "zzz"
        await model.field.settled()
        #expect(model.target == nil)
        #expect(!model.canChoose)
    }

    @Test func goingToTheMarkedFolderShowsIt() async {
        let model = await chooser()
        model.openField()
        model.field.text = "acme"
        await model.showMarked()
        #expect(model.shown == Self.acme)
        #expect(!model.isFieldOpen)
        #expect(model.folders.isEmpty)
    }

    @Test func placesAreTheFavoritesAndLocations() async {
        let model = await chooser()
        #expect(model.favorites.map(\.name) == ["Downloads"])
        #expect(model.locations.map(\.name) == ["Home"])
        model.showPlaces()
        #expect(model.target == nil)
        #expect(!model.canChoose)
        await model.show("/Home")
        #expect(!model.showsPlaces)
        #expect(model.target == "/Home")
    }

    @Test func aFolderThatCannotBeReadLeavesTheListAsItIs() async {
        let model = await chooser()
        await model.show("/gone")
        #expect(model.shown == Self.downloads)
    }
}
