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
    private static let width: CGFloat = 460
    private static let noteIndent: CGFloat = 20
    private static let noteSpacing: CGFloat = 3
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private var folder: WatchedFolder
    private let isNew: Bool
    /// Called with how to watch the folder, or nil when the user cancelled.
    var finish: (WatchedFolder?) -> Void = { _ in }

    private lazy var there = ClosureCheckbox(
        title: String(localized: "Also the files already there")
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
        there.title = String(localized: "Also the \(count) files already there")
    }

    override func loadView() {
        let name = (folder.path as NSString).lastPathComponent
        let title = NSTextField(labelWithString: String(localized: "Watch “\(name)”"))
        title.font = .preferredFont(forTextStyle: .headline)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let leave = SettingsList.note(
            String(
                localized:
                    "Treewise reads each new PDF, .txt and .md file here to see where it belongs. Nothing is moved until you file it."
            ), width: Self.innerWidth)
        let more = LinkButton(String(localized: "More About This…")) {
            SmartFilingAboutWindow.shared.show()
        }
        there.state = folder.includesFilesThere ? .on : .off
        let stack = SheetLayout.column(
            [title, leave, more, SettingsList.subheading(String(localized: "Propose by Itself"))]
                + sureness()
                + [
                    SettingsList.subheading(String(localized: "Which Files")),
                    noted(
                        there, String(localized: "Without this, only files added from now on.")),
                    buttons(),
                ])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
    }

    /// When Treewise proposes unasked: always when sure of one folder, and if the user wants
    /// when sure of one of three.
    private func sureness() -> [NSView] {
        let one = ClosureCheckbox(title: String(localized: "When sure of one folder")) { _ in }
        one.state = .on
        one.isEnabled = false
        let three = ClosureCheckbox(
            title: String(localized: "Also when sure it is one of three folders")
        ) { [weak self] in self?.folder.proposesOneOfThree = $0 }
        three.state = folder.proposesOneOfThree ? .on : .off
        return [
            noted(
                one,
                String(localized: "Right at least 95 times in 100, by what your folders showed.")),
            noted(
                three, String(localized: "With a lighter mark; you choose which of the three.")),
        ]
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

    /// A checkbox with a note under it, in line with its title.
    private func noted(_ box: NSButton, _ text: String) -> NSView {
        let note = SettingsList.note(text, width: Self.innerWidth - Self.noteIndent)
        let row = NSStackView(views: [note])
        row.edgeInsets = NSEdgeInsets(top: 0, left: Self.noteIndent, bottom: 0, right: 0)
        let stack = NSStackView(views: [box, row])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.noteSpacing
        return stack
    }
}
