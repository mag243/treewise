import AppKit
import TreewiseCore
import TreewiseUI

/// A window with one item's history (ADR 0153), "History of Parser.swift — tidepool": its
/// commits at the left, the chosen one's changes at the right. It stays with its item,
/// whatever the browser shows, reads while open and stops git when it closes.
@MainActor
final class HistoryWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private static let size = NSSize(width: 960, height: 620)
    private static let listWidth: CGFloat = 300
    private static let listMinimum: CGFloat = 200
    private static let diffMinimum: CGFloat = 320
    private static let autosaveName = "TreewiseHistoryWindow"

    let model: FileHistoryModel
    private lazy var list = HistoryCommitList { [weak self] in self?.model.selection = $0 }
    private lazy var diffView = HistoryDiffView { [weak self] in self?.model.showAll() }
    /// A commit to choose once read, as one clicked in the details pane.
    private var pendingChoice: GitCommit.ID?
    private let closed: () -> Void

    init(model: FileHistoryModel, choosing commit: GitCommit.ID?, closed: @escaping () -> Void) {
        self.model = model
        pendingChoice = commit
        self.closed = closed
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: true)
        window.title = HistoryWindowController.title(of: model.subject)
        window.isReleasedWhenClosed = false
        window.setAccessibilityIdentifier("historyWindow")
        super.init(window: window)
        window.delegate = self
        window.contentView = makeContent()
        window.center()
        window.setFrameAutosaveName(Self.autosaveName)
        model.start()
        Observing.follow(self) { $0.update() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Chooses `commit` once it is read, as when the details pane opens the window on it.
    func choose(_ commit: GitCommit.ID?) {
        pendingChoice = commit
        update()
    }

    private func update() {
        if let pending = pendingChoice, model.commits.contains(where: { $0.id == pending }) {
            pendingChoice = nil
            model.selection = .commit(pending)
        }
        list.show(model)
        diffView.show(model)
    }

    private func makeContent() -> NSView {
        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.addArrangedSubview(list.scroll)
        split.addArrangedSubview(diffView)
        list.scroll.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.listMinimum)
            .isActive = true
        diffView.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.diffMinimum)
            .isActive = true
        split.setHoldingPriority(.defaultLow, forSubviewAt: 1)
        DispatchQueue.main.async { split.setPosition(Self.listWidth, ofDividerAt: 0) }
        return split
    }

    private static func title(of subject: FileHistorySubject) -> String {
        let repository = (subject.repository.top.rawValue as NSString).lastPathComponent
        return String(localized: "History of \(subject.name) — \(repository)")
    }

    // MARK: - Copying

    /// ⌘C in the list copies the chosen commit's hash; in the diff, the text selected.
    @objc func copy(_ sender: Any?) {
        guard let commit = list.chosenCommit else { return }
        HistoryCommitList.copy(commit.id)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(copy(_:)) ? list.chosenCommit != nil : true
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        model.stop()
        closed()
    }
}
