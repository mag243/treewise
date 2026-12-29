import AppKit
import TreewiseCore
import TreewiseUI

/// What applying the overview did, and the way back.
@MainActor
final class NameReviewResultView: NSView, NSTableViewDataSource, NSTableViewDelegate {

    private let names: [String]
    private lazy var undoButton = ClosureButton(
        title: String(localized: "Undo Rename"), run: { [weak self] in self?.undo() })
    private let done: @MainActor () -> Void
    /// The renaming, once it is registered for Undo.
    private var step: UndoMark?

    /// The view for `outcome`; `done` closes, also after Undo Rename.
    init(outcome: BatchRenameOutcome, done: @escaping @MainActor () -> Void) {
        names = outcome.renamed.map(\.item.name)
        self.done = done
        super.init(frame: .zero)
        undoButton.isHidden = true
        let title = NSTextField(
            labelWithString: String(localized: "\(outcome.renamed.count) items renamed"))
        title.font = .preferredFont(forTextStyle: .headline)
        var views: [NSView] = [title]
        if let failure = outcome.failure { views.append(Self.warning(failure)) }
        views.append(list())
        let doneButton = ClosureButton(title: String(localized: "Done"), run: done)
        let buttons = SheetLayout.buttonRow(cancel: nil, confirm: doneButton)
        buttons.insertView(undoButton, at: 0, in: .trailing)
        views.append(buttons)
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = SheetLayout.spacing
        stack.edgeInsets = SheetLayout.insets
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        for view in views {
            view.widthAnchor.constraint(
                equalTo: stack.widthAnchor, constant: -SheetLayout.margin * 2
            ).isActive = true
        }
    }

    private func undo() {
        step?.undo()
        done()
    }

    /// Offers Undo Rename for as long as Undo takes back `step` (ADR 0215).
    func offerUndo(of step: UndoMark?) {
        self.step = step
        Observing.follow(self) { $0.undoButton.isHidden = $0.step?.isNext != true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func list() -> NSView {
        let table = NSTableView()
        table.addTableColumn(NSTableColumn(identifier: .init("name")))
        table.headerView = nil
        table.style = .inset
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        return scroll
    }

    private static func warning(_ failure: BatchRenameOutcome.Failure) -> NSView {
        let text: String
        if let temporary = failure.leftUnderTemporaryName {
            text = String(
                localized:
                    "Stopped: a name could not be given. A file is left as \(temporary); Undo Rename puts it back."
            )
        } else {
            text = String(
                localized: "Stopped: a name could not be given, and the rest stayed as it was.")
        }
        let icon = NSImageView(
            image: NSImage(
                systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
                ?? NSImage())
        icon.contentTintColor = Tint.problem
        let label = NSTextField(wrappingLabelWithString: text)
        label.textColor = Tint.problem
        return NSStackView(views: [icon, label])
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        names.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let name = NSTextField(labelWithString: names[row])
        name.isSelectable = true
        return name
    }
}
