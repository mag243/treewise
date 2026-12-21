import AppKit
import TreewiseFileSystem
import TreewiseUI

/// The line below the folders Treewise learns from: what it keeps of them on this Mac, the
/// limit as a menu in that sentence, and Make Room… while there is none (ADR 0192).
@MainActor
final class SmartFilingRoomRow {
    private let keeper: SmartFilingKeeper
    private let words = NSTextField(labelWithString: "")
    private let limits = NSPopUpButton(frame: .zero, pullsDown: false)
    private let makeRoom: LinkButton
    /// The row itself, for the tab's stack.
    let view: NSStackView

    /// Creates the row; `onMakeRoom` shows the folders largest first.
    init(keeper: SmartFilingKeeper, onMakeRoom: @escaping @MainActor () -> Void) {
        self.keeper = keeper
        makeRoom = LinkButton(String(localized: "Make Room…"), run: onMakeRoom)
        words.textColor = .secondaryLabelColor
        for bytes in SmartFilingStore.limits {
            limits.addItem(withTitle: SmartFilingReportText.limit(bytes))
            limits.lastItem?.tag = bytes
        }
        limits.setAccessibilityLabel(String(localized: "Limit"))
        view = NSStackView(views: [words, limits, makeRoom])
        view.alignment = .firstBaseline
        limits.target = self
        limits.action = #selector(chooseLimit(_:))
    }

    /// Shows what is kept now.
    func update() {
        words.stringValue = SmartFilingReportText.room(kept: keeper.keptInAll)
        limits.selectItem(withTag: keeper.limit)
        let didNotFit = keeper.learned.contains { $0.status == .failed(.tooMuch) }
        makeRoom.isHidden = !didNotFit && keeper.keptInAll <= keeper.limit
    }

    @objc private func chooseLimit(_ sender: NSPopUpButton) {
        let bytes = sender.selectedTag()
        Task { [keeper] in await keeper.setLimit(bytes) }
    }
}
