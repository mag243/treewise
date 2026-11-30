import AppKit
import TreewiseCore

/// Completes keywords in a text field while a pattern is typed (ADR 0156): the field's
/// delegate tells it each change and each command of the field editor, and hears of what
/// it writes as of any change; it opens the list
/// under `{`, narrows it as the user types, and writes the row taken. The rules are
/// `KeywordCompletion`'s; this only shows them.
@MainActor
final class KeywordCompleter {
    private let keywords: @MainActor () -> [CompletionKeyword]
    /// Whether the field holds a shell command, where `${` is the shell's.
    private let isShell: Bool
    private let panel: KeywordCompletionPanel
    private var completion: KeywordCompletion?
    private weak var editor: NSTextView?
    /// Follows the cursor of the field editor while the list is open.
    private var watching: (any NSObjectProtocol)?

    /// A completer of `keywords`, which are read each time the list opens; its rows are
    /// coloured by `marks`, as the field colours its text.
    init(
        keywords: @escaping @MainActor () -> [CompletionKeyword],
        marks: @escaping @MainActor (String) -> [ColoredRange], isShell: Bool = false
    ) {
        self.keywords = keywords
        self.isShell = isShell
        panel = KeywordCompletionPanel(marks: marks)
        panel.onPick = { [weak self] row in self?.take(row) }
    }

    /// The text changed: opens, narrows or closes the list for the text before the cursor.
    func textChanged(in editor: NSTextView) {
        update(in: editor)
    }

    /// Handles the field editor's `selector` while the list is open, or ⌥Esc (Complete) to
    /// open it; returns whether it did.
    func handle(_ selector: Selector, in editor: NSTextView) -> Bool {
        if selector == #selector(NSResponder.complete(_:)) {
            update(in: editor)
            return true
        }
        guard completion != nil else { return false }
        switch selector {
        case #selector(NSResponder.moveDown(_:)): panel.move(by: 1)
        case #selector(NSResponder.moveUp(_:)): panel.move(by: -1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
            take(panel.chosen)
        case #selector(NSResponder.cancelOperation(_:)): leave(in: editor)
        default: return false
        }
        return true
    }

    /// Closes the list, as when the field loses the focus.
    func close() {
        completion = nil
        panel.hide()
        if let watching { NotificationCenter.default.removeObserver(watching) }
        watching = nil
    }

    /// While the list is open, a cursor moved by a key or a click moves it along, or closes
    /// it where no keyword is typed; moving the cursor never opens it, as it is no typing.
    private func watch(_ editor: NSTextView) {
        guard watching == nil else { return }
        watching = NotificationCenter.default.addObserver(
            forName: NSTextView.didChangeSelectionNotification, object: editor, queue: .main
        ) { [weak self, weak editor] _ in
            MainActor.assumeIsolated {
                guard let self, let editor, self.completion != nil else { return }
                self.update(in: editor)
            }
        }
    }

    private func update(in editor: NSTextView) {
        self.editor = editor
        let cursor = editor.selectedRange()
        guard cursor.length == 0,
            let found = KeywordCompletion(
                text: editor.string, cursor: cursor.location, keywords: keywords(),
                isShell: isShell),
            let window = editor.window
        else { return close() }
        completion = found
        watch(editor)
        var brace = editor.firstRect(
            forCharacterRange: NSRange(location: found.start, length: 1), actualRange: nil)
        if brace == .zero { brace = window.convertToScreen(editor.convert(editor.bounds, to: nil)) }
        panel.show(found.rows, below: NSPoint(x: brace.minX, y: brace.minY), on: window)
    }

    private func take(_ row: Int) {
        guard let completion, let editor, completion.rows.indices.contains(row) else { return }
        let taken = completion.rows[row]
        let written = completion.writing(taken, in: editor.string)
        write(written, in: editor)
        if case .choosingFormat = taken { update(in: editor) } else { close() }
    }

    /// Esc: in a format, leaves the keyword as it is; elsewhere only closes the list.
    private func leave(in editor: NSTextView) {
        if let left = KeywordCompletion.leavingFormat(
            in: editor.string, cursor: editor.selectedRange().location, keywords: keywords())
        {
            write(left, in: editor)
        }
        close()
    }

    private func write(_ written: (text: String, cursor: Int), in editor: NSTextView) {
        let whole = NSRange(location: 0, length: (editor.string as NSString).length)
        guard editor.shouldChangeText(in: whole, replacementString: written.text) else { return }
        editor.replaceCharacters(in: whole, with: written.text)
        editor.setSelectedRange(NSRange(location: written.cursor, length: 0))
        // Tells the field's delegate, which colours the text and keeps it.
        editor.didChangeText()
    }
}
