import AppKit

/// The one checkbox above a checklist, for every row in it (ADR 0199, ADR 0200): mixed while
/// some are checked, and hidden for a list of one.
@MainActor
final class CheckAllBox: NSButton {
    private let change: @MainActor (Bool) -> Void
    private var isEveryChecked = false

    /// A checkbox that asks `change` to check every row, or none.
    init(change: @escaping @MainActor (Bool) -> Void) {
        self.change = change
        super.init(frame: .zero)
        // AppKit names a button without a title "Button".
        title = ""
        setButtonType(.switch)
        allowsMixedState = true
        target = self
        action = #selector(clicked)
        setAccessibilityIdentifier("checkAllFolders")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows that `checked` of the `count` rows are checked.
    func show(_ checked: Int, of count: Int) {
        isHidden = count < 2
        isEveryChecked = checked == count
        state = checked == 0 ? .off : isEveryChecked ? .on : .mixed
    }

    /// A click checks every row, unless every one is checked already.
    @objc private func clicked() { change(!isEveryChecked) }
}
