import AppKit
import TreewiseCore

/// Runs the field for a pattern, or a command (ADR 0155): each field in its colour, and
/// what is typed, Return and leaving the field reported to closures. A token
/// clicked in the list of fields lands where the cursor was, or replaces what
/// was selected, not at the end.
@MainActor
final class PatternFieldDriver: NSObject, NSTextFieldDelegate {
    let field: SelectionKeepingField
    /// Called with the text after each change.
    var onChange: (String) -> Void = { _ in }
    var onSubmit: () -> Void = {}
    /// Called when the field loses the focus.
    var onEndEditing: () -> Void = {}
    /// The coloured stretches of a text: a pattern's fields unless told otherwise.
    private let marks: @MainActor (String) -> [ColoredRange]
    /// Completes keywords as they are typed, once told which (ADR 0156).
    private var completer: KeywordCompleter?

    init(
        text: String,
        marks: @escaping @MainActor (String) -> [ColoredRange] = FieldColors.marks(inPattern:)
    ) {
        field = SelectionKeepingField(string: text)
        self.marks = marks
        super.init()
        field.font = TextStyle.pattern
        field.delegate = self
        field.lastSelection = NSRange(location: (text as NSString).length, length: 0)
        field.mark(marks(text))
    }

    /// Shows `text`, unless the field is being typed in.
    func show(_ text: String) {
        guard field.currentEditor() == nil, field.stringValue != text else { return }
        field.stringValue = text
        field.mark(marks(text))
    }

    /// Shows `text` even while the field is being edited, as when it shows another item;
    /// the cursor goes to its end.
    func replace(with text: String) {
        field.stringValue = text
        if let editor = field.currentEditor() {
            editor.string = text
            editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        }
        field.mark(marks(text))
        field.fitText()
    }

    /// Completes `keywords` under `{` as the field is typed in; they are read each time the
    /// list opens (ADR 0156). In a shell command, `isShell`, `${` is the shell's.
    func completes(
        _ keywords: @escaping @MainActor () -> [CompletionKeyword], isShell: Bool = false
    ) {
        completer = KeywordCompleter(keywords: keywords, marks: marks, isShell: isShell)
    }

    /// Puts `token` in place of the remembered selection.
    func insert(_ token: String) {
        field.insert(token)
        field.mark(marks(field.stringValue))
        field.fitText()
        onChange(field.stringValue)
    }

    func controlTextDidChange(_ notification: Notification) {
        field.mark(marks(field.stringValue))
        field.fitText()
        if let editor = field.currentEditor() as? NSTextView { completer?.textChanged(in: editor) }
        onChange(field.stringValue)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        completer?.close()
        onEndEditing()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector)
        -> Bool
    {
        if completer?.handle(selector, in: textView) == true { return true }
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        onSubmit()
        return true
    }
}

/// A text field that remembers its selection after it loses the focus, as it does when
/// a button beside it is clicked.
final class SelectionKeepingField: MarkingTextField {
    var lastSelection = NSRange(location: 0, length: 0)
    /// Whether a text too long for the field goes on the next line and the field grows,
    /// instead of scrolling out of sight.
    var growsWithText = false {
        didSet {
            usesSingleLineMode = !growsWithText
            cell?.wraps = growsWithText
            cell?.isScrollable = !growsWithText
            lineBreakMode = growsWithText ? .byWordWrapping : .byClipping
            setContentHuggingPriority(.defaultLow, for: .horizontal)
            setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: NSSize {
        guard growsWithText, let cell, bounds.width > 0 else { return super.intrinsicContentSize }
        let room = NSRect(x: 0, y: 0, width: bounds.width, height: .greatestFiniteMagnitude)
        return NSSize(
            width: NSView.noIntrinsicMetric, height: cell.cellSize(forBounds: room).height)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let isOther = newSize.width != frame.width
        super.setFrameSize(newSize)
        if growsWithText, isOther { invalidateIntrinsicContentSize() }
    }

    /// Takes the height the text needs now, as after each change of it.
    func fitText() {
        if growsWithText { invalidateIntrinsicContentSize() }
    }

    @objc func textViewDidChangeSelection(_ notification: Notification) {
        if let editor = notification.object as? NSTextView {
            lastSelection = editor.selectedRange()
        }
    }

    /// Puts text in place of the remembered selection, and the cursor after it.
    func insert(_ token: String) {
        let current = stringValue as NSString
        let range = NSIntersectionRange(lastSelection, NSRange(location: 0, length: current.length))
        let place =
            range.length == 0 && lastSelection.location > current.length
            ? NSRange(location: current.length, length: 0) : range
        stringValue = current.replacingCharacters(in: place, with: token)
        let after = NSRange(location: place.location + (token as NSString).length, length: 0)
        lastSelection = after
        window?.makeFirstResponder(self)
        currentEditor()?.selectedRange = after
    }
}
