import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseUI

/// Settings' Smart Filing tab (ADR 0188): the folders Treewise learns from and those it watches,
/// each list with + and − below it as the other lists in Settings have, and More About This.
/// The tab is there only while Smart Filing is on and may work.
@MainActor
final class SmartFilingSettingsTab: NSViewController {
    private static let listHeight: CGFloat = 130
    private static let groupSpacing: CGFloat = 20

    private let keeper: SmartFilingKeeper
    private let learned = SmartFilingFolderList(
        identifier: "smartFilingLearned", add: String(localized: "Add Folder to Learn From"))
    private let watched = SmartFilingFolderList(
        identifier: "smartFilingWatched", add: String(localized: "Add Folder to Watch"))
    private lazy var report = SettingsForm.button("Report…") { [weak self] in self?.showReport() }
    private lazy var changeLearned = SettingsForm.button("Edit Folders…") { [weak self] in
        self?.changeSelectedLearned()
    }
    private lazy var changeWatched = SettingsForm.button("Edit…") { [weak self] in
        self?.changeSelectedWatched()
    }
    private lazy var room = SmartFilingRoomRow(keeper: keeper) { [weak self] in
        self?.isLargestFirst = true
        self?.update()
    }
    /// Whether the folders Treewise learns from show the one that keeps most first, after
    /// Make Room… (ADR 0192).
    private var isLargestFirst = false

    init(keeper: SmartFilingKeeper) {
        self.keeper = keeper
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        learned.onAdd = { [weak self] in self?.addLearned() }
        learned.onRemove = { [weak self] in self?.forget() }
        learned.onOpen = { [weak self] in self?.changeSelectedLearned() }
        learned.onSelect = { [weak self] in self?.enableButtons() }
        watched.onAdd = { [weak self] in self?.addWatched() }
        watched.onRemove = { [weak self] in self?.stopWatching() }
        watched.onOpen = { [weak self] in self?.changeSelectedWatched() }
        watched.onSelect = { [weak self] in self?.enableButtons() }
        let more = LinkButton(String(localized: "More About This…")) {
            SmartFilingService.showMoreAbout()
        }
        let stack = NSStackView(views: [
            learned.section(
                String(localized: "Folders Treewise Learns From"), height: Self.listHeight,
                buttons: [report, changeLearned],
                note: String(
                    localized:
                        "Treewise reads documents in these folders to learn what belongs where."
                )),
            room.view,
            watched.section(
                String(localized: "Folders Treewise Watches"), height: Self.listHeight,
                buttons: [changeWatched],
                note: String(
                    localized:
                        "When a new PDF, .txt or .md file arrives in one of these folders, Treewise suggests where it belongs. Nothing is moved until you choose File."
                )),
            more,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.groupSpacing
        view = SettingsList.pane(stack)
        Observing.follow(self) { $0.update() }
        SettingsList.fit(self)
    }

    private func update() {
        let device = keeper.newSource.device ?? ""
        let folders =
            isLargestFirst ? keeper.learned.sorted { $0.kept > $1.kept } : keeper.learned
        learned.show(
            folders.map { learned in
                let isProblem = if case .failed = learned.status { true } else { false }
                return SmartFilingFolderList.Row(
                    id: learned.id, path: learned.folder.path,
                    detail: SmartFilingReportText.line(
                        of: learned, on: device, showsSize: isLargestFirst),
                    isProblem: isProblem)
            })
        watched.show(
            keeper.watched.map {
                .init(
                    id: $0.id.uuidString, path: $0.path, detail: SmartFilingReportText.line(of: $0),
                    isProblem: false)
            })
        room.update()
        enableButtons()
    }

    private func enableButtons() {
        report.isEnabled = selectedLearned?.knowledge?.report != nil
        changeLearned.isEnabled = selectedLearned != nil
        changeWatched.isEnabled = selectedWatched != nil
    }

    private var selectedLearned: SmartFilingKeeper.Learned? {
        keeper.learned.first { $0.id == learned.selection }
    }

    private var selectedWatched: WatchedFolder? {
        keeper.watched.first { $0.id.uuidString == watched.selection }
    }

    // MARK: - The folders Treewise learns from

    private func addLearned() {
        guard let window = view.window else { return }
        SmartFilingService.chooseFolder(
            String(localized: "Choose a Folder to Learn From"), on: window
        ) { [weak self] folder in
            guard let self else { return }
            switch keeper.overlap(of: folder) {
            case .inside(let outer)?: refuse(outer, on: window)
            case .above(let inner)?: offerToReplace(inner, with: folder, on: window)
            case nil:
                // One that is on the list already shows as it is.
                let known = keeper.learned.first { $0.folder.path == folder.rawValue }
                present(
                    SmartFilingSourceModel(
                        folder: folder, source: known?.folder.source ?? keeper.newSource,
                        isNew: known == nil))
            }
        }
    }

    /// A folder inside one learned from is read already (ADR 0187).
    private func refuse(_ outer: SmartFilingFolder, on window: NSWindow) {
        let alert = NSAlert()
        let words = SmartFilingOverlapText.message(outer)
        alert.messageText = words.title
        alert.informativeText = words.detail
        alert.addButton(withTitle: String(localized: "OK"))
        alert.beginSheetModal(for: window)
    }

    /// A folder above those learned from takes their place, so nothing counts twice.
    private func offerToReplace(
        _ inner: [SmartFilingFolder], with folder: FileItem.ID, on window: NSWindow
    ) {
        let alert = NSAlert()
        let words = SmartFilingOverlapText.question(inner, folder: folder)
        alert.messageText = words.title
        alert.informativeText = words.detail
        alert.addButton(withTitle: String(localized: "Replace"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            present(
                SmartFilingSourceModel(
                    folder: folder, source: keeper.newSource, isNew: true,
                    replacing: inner.map(\.id)))
        }
    }

    private func changeSelectedLearned() {
        guard let folder = selectedLearned?.folder else { return }
        present(
            SmartFilingSourceModel(
                folder: FileItem.ID(folder.path), source: folder.source, isNew: false))
    }

    private func present(_ model: SmartFilingSourceModel) {
        guard let window = view.window else { return }
        SmartFilingSourceSheet.present(model, keeper: keeper, on: window)
    }

    private func showReport() {
        guard let window = view.window, let id = selectedLearned?.id else { return }
        SmartFilingReportSheet.present(of: id, keeper: keeper, on: window) { [weak self] in
            self?.changeSelectedLearned()
        }
    }

    /// Removes what was kept of the folder too, at once (ADR 0187).
    private func forget() {
        guard let id = selectedLearned?.id else { return }
        Task { [keeper] in await keeper.forget(id) }
    }

    // MARK: - The folders Treewise watches

    private func addWatched() {
        guard let window = view.window else { return }
        SmartFilingService.chooseFolder(
            String(localized: "Choose a Folder to Watch"), on: window
        ) { [weak self] folder in
            guard let self, let window = view.window else { return }
            let known = keeper.watched.first { $0.path == folder.rawValue }
            SmartFilingWatchSheet.present(
                known ?? keeper.newWatchedFolder(at: folder), isNew: known == nil,
                keeper: keeper, on: window)
        }
    }

    private func changeSelectedWatched() {
        guard let window = view.window, let folder = selectedWatched else { return }
        SmartFilingWatchSheet.present(folder, isNew: false, keeper: keeper, on: window)
    }

    private func stopWatching() {
        guard let folder = selectedWatched else { return }
        Task { await keeper.stopWatching(folder.id) }
    }
}
