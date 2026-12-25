import AppKit
import TreewiseCore
import TreewiseUI

/// The sheet where the user has Treewise watch a folder, or changes how (ADR 0186, ADR 0187).
@MainActor
enum SmartFilingWatchSheet {
    /// How long opening waits for the files to be counted; after that no number is said.
    private static let grace: Duration = .milliseconds(400)
    /// Whether a sheet is about to open, so a second click opens no second one.
    private static var isOpening = false

    static func present(
        _ folder: WatchedFolder, isNew: Bool, keeper: SmartFilingKeeper, on window: NSWindow
    ) {
        guard !isOpening else { return }
        isOpening = true
        let counting = Task { await keeper.documentsThere(in: FileItem.ID(folder.path)) }
        Task {
            // Counted before the sheet opens, as a text that changes under the eye is not read.
            let count = await counting.value(within: grace)
            isOpening = false
            guard window.isVisible else { return }
            open(folder, isNew: isNew, there: count, keeper: keeper, on: window)
        }
    }

    private static func open(
        _ folder: WatchedFolder, isNew: Bool, there count: Int?, keeper: SmartFilingKeeper,
        on window: NSWindow
    ) {
        let sheet = SmartFilingWatchController(folder: folder, isNew: isNew, there: count)
        let sheetWindow = NSWindow(contentViewController: sheet)
        sheet.finish = { [weak window, weak sheetWindow] watched in
            guard let window, let sheetWindow else { return }
            window.endSheet(sheetWindow)
            if let watched { Task { await keeper.watch(watched) } }
        }
        window.beginSheet(sheetWindow)
    }
}

@MainActor
private final class SmartFilingWatchController: NSViewController {
    private static let width = SheetLayout.width
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private var folder: WatchedFolder
    private let isNew: Bool
    /// How many files are there; nil when counting them took too long.
    private let count: Int?
    /// Called with how to watch the folder, or nil when the user cancelled.
    var finish: (WatchedFolder?) -> Void = { _ in }

    private lazy var there = ClosureCheckbox(
        title: count.map {
            String(localized: "Also suggest folders for the \($0) files already here")
        } ?? String(localized: "Also suggest folders for the files already here")
    ) { [weak self] in self?.folder.includesFilesThere = $0 }

    init(folder: WatchedFolder, isNew: Bool, there count: Int?) {
        self.folder = folder
        self.count = count
        self.isNew = isNew
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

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
