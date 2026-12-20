import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// Settings' Filing tab (ADR 0188): the folders Treewise learns from and those it watches,
/// each list with + and − below it as the other lists in Settings have, and More About This.
/// The tab is there only while Smart Filing is on and may work.
@MainActor
final class FilingSettingsTab: NSViewController {
    private static let listHeight: CGFloat = 130
    private static let groupSpacing: CGFloat = 20

    private let keeper: FilingKeeper
    private let learned = FilingFolderList(
        identifier: "filingLearned", add: String(localized: "Add Folder to Learn From"))
    private let watched = FilingFolderList(
        identifier: "filingWatched", add: String(localized: "Add Folder to Watch"))
    private lazy var report = SettingsForm.button("Report…") { [weak self] in self?.showReport() }
    private lazy var changeLearned = SettingsForm.button("Change Folders…") { [weak self] in
        self?.changeSelectedLearned()
    }
    private lazy var changeWatched = SettingsForm.button("Change…") { [weak self] in
        self?.changeSelectedWatched()
    }

    init(keeper: FilingKeeper) {
        self.keeper = keeper
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        learned.onAdd = { [weak self] in self?.addLearned() }
        learned.onRemove = { [weak self] in self?.askToForget() }
        learned.onOpen = { [weak self] in self?.changeSelectedLearned() }
        learned.onSelect = { [weak self] in self?.enableButtons() }
        watched.onAdd = { [weak self] in self?.addWatched() }
        watched.onRemove = { [weak self] in self?.stopWatching() }
        watched.onOpen = { [weak self] in self?.changeSelectedWatched() }
        watched.onSelect = { [weak self] in self?.enableButtons() }
        let more = LinkButton(String(localized: "More About This…")) {
            FilingAboutWindow.shared.show()
        }
        let stack = NSStackView(views: [
            learned.section(
                String(localized: "Folders Treewise Learns From"), height: Self.listHeight,
                buttons: [report, changeLearned],
                note: String(
                    localized:
                        "Treewise proposes these folders and those below them. To learn what belongs where, it reads the names there and the most recent documents of each folder, on this Mac, and keeps what it found, not their text. Nothing is sent anywhere."
                )),
            watched.section(
                String(localized: "Folders Treewise Watches"), height: Self.listHeight,
                buttons: [changeWatched],
                note: String(
                    localized:
                        "A new PDF, .txt or .md file in a watched folder is read, and when Treewise is sure where it belongs, a guess is ready there. Nothing is moved until you file it."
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
        learned.show(
            keeper.learned.map { learned in
                let isProblem = if case .failed = learned.status { true } else { false }
                return FilingFolderList.Row(
                    id: learned.id, path: learned.folder.path,
                    detail: FilingReportText.line(of: learned, on: device),
                    isProblem: isProblem)
            })
        watched.show(
            keeper.watched.map {
                .init(
                    id: $0.id.uuidString, path: $0.path, detail: FilingReportText.line(of: $0),
                    isProblem: false)
            })
        enableButtons()
    }

    private func enableButtons() {
        report.isEnabled = selectedLearned?.knowledge?.report != nil
        changeLearned.isEnabled = selectedLearned != nil
        changeWatched.isEnabled = selectedWatched != nil
    }

    private var selectedLearned: FilingKeeper.Learned? {
        keeper.learned.first { $0.id == learned.selection }
    }

    private var selectedWatched: WatchedFolder? {
        keeper.watched.first { $0.id.uuidString == watched.selection }
    }

    // MARK: - The folders Treewise learns from

    private func addLearned() {
        guard let window = view.window else { return }
        FilingService.chooseFolder(on: window) { [weak self] folder in
            guard let self else { return }
            // One that is on the list already shows as it is.
            let known = keeper.learned.first { $0.folder.path == folder.rawValue }
            present(
                FilingSourceModel(
                    folder: folder, source: known?.folder.source ?? keeper.newSource,
                    isNew: known == nil))
        }
    }

    private func changeSelectedLearned() {
        guard let folder = selectedLearned?.folder else { return }
        present(
            FilingSourceModel(
                folder: FileItem.ID(folder.path), source: folder.source, isNew: false))
    }

    private func present(_ model: FilingSourceModel) {
        guard let window = view.window else { return }
        FilingSourceSheet.present(model, keeper: keeper, on: window)
    }

    private func showReport() {
        guard let window = view.window, let id = selectedLearned?.id else { return }
        FilingReportSheet.present(of: id, keeper: keeper, on: window) { [weak self] in
            self?.changeSelectedLearned()
        }
    }

    /// Removing a folder removes what was kept of it at once, so it asks first.
    private func askToForget() {
        guard let window = view.window, let folder = selectedLearned?.folder else { return }
        let name = (folder.path as NSString).lastPathComponent
        let alert = NSAlert()
        alert.messageText = String(localized: "Stop learning from “\(name)”?")
        alert.informativeText = String(
            localized:
                "What Treewise learned from this folder is removed, on your other devices too. The folder and its documents stay as they are."
        )
        alert.addButton(withTitle: String(localized: "Stop Learning")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [keeper] response in
            guard response == .alertFirstButtonReturn else { return }
            Task { await keeper.forget(folder.id) }
        }
    }

    // MARK: - The folders Treewise watches

    private func addWatched() {
        guard let window = view.window else { return }
        FilingService.chooseFolder(on: window) { [weak self] folder in
            guard let self, let window = view.window else { return }
            let known = keeper.watched.first { $0.path == folder.rawValue }
            FilingWatchSheet.present(
                known ?? keeper.newWatchedFolder(at: folder), isNew: known == nil,
                keeper: keeper, on: window)
        }
    }

    private func changeSelectedWatched() {
        guard let window = view.window, let folder = selectedWatched else { return }
        FilingWatchSheet.present(folder, isNew: false, keeper: keeper, on: window)
    }

    private func stopWatching() {
        guard let folder = selectedWatched else { return }
        Task { await keeper.stopWatching(folder.id) }
    }
}
