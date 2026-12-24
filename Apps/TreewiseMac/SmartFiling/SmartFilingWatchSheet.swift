import AppKit
import TreewiseCore
import TreewiseUI

/// The sheet where the user has Treewise watch a folder, or changes how (ADR 0186, ADR 0187).
@MainActor
enum SmartFilingWatchSheet {
    static func present(
        _ folder: WatchedFolder, isNew: Bool, keeper: SmartFilingKeeper, on window: NSWindow
    ) {
        let sheet = SmartFilingWatchController(folder: folder, isNew: isNew)
        let sheetWindow = NSWindow(contentViewController: sheet)
        sheet.finish = { [weak window, weak sheetWindow] watched in
            guard let window, let sheetWindow else { return }
            window.endSheet(sheetWindow)
            if let watched { Task { await keeper.watch(watched) } }
        }
        window.beginSheet(sheetWindow)
        Task {
            sheet.showCount(await keeper.documentsThere(in: FileItem.ID(folder.path)))
        }
    }
}

@MainActor
private final class SmartFilingWatchController: NSViewController {
    private static let width = SheetLayout.width
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private var folder: WatchedFolder
    private let isNew: Bool
    /// Called with how to watch the folder, or nil when the user cancelled.
    var finish: (WatchedFolder?) -> Void = { _ in }

    private lazy var there = ClosureCheckbox(
        title: String(localized: "Also suggest folders for the files already here")
    ) { [weak self] in self?.folder.includesFilesThere = $0 }

    init(folder: WatchedFolder, isNew: Bool) {
        self.folder = folder
        self.isNew = isNew
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Says how many files are there, once they are counted.
    func showCount(_ count: Int) {
        there.title = String(localized: "Also suggest folders for the \(count) files already here")
    }

    override func loadView() {
        let name = ShortName.text(
            (folder.path as NSString).lastPathComponent, most: ShortName.mostInTitle)
        let title = SheetLayout.title(String(localized: "Watch “\(name)”"))
        title.toolTip = (folder.path as NSString).lastPathComponent
        let leave = SettingsList.note(
            String(
                localized:
                    "When a new PDF, .txt or .md file arrives here, Treewise suggests where it belongs. Nothing is moved until you choose File."
            ), width: Self.innerWidth)
        let more = LinkButton(String(localized: "More About This…")) {
            SmartFilingService.showMoreAbout()
        }
        there.state = folder.includesFilesThere ? .on : .off
        let few = ClosureCheckbox(
            title: String(
                localized: "If Treewise is not certain, let me choose from a few folders")
        ) { [weak self] in self?.folder.proposesOneOfThree = $0 }
        few.state = folder.proposesOneOfThree ? .on : .off
        let stack = SheetLayout.column([title, leave, more, few, there, buttons()])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
    }

    private func buttons() -> NSView {
        let cancel = ClosureButton(title: String(localized: "Cancel")) { [weak self] in
            self?.finish(nil)
        }
        let confirm = ClosureButton(
            title: isNew ? String(localized: "Watch") : String(localized: "Save")
        ) { [weak self] in
            guard let self else { return }
            finish(folder)
        }
        let row = SheetLayout.buttonRow(cancel: cancel, confirm: confirm)
        row.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        return row
    }
}
