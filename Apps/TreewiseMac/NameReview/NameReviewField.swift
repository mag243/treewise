import AppKit
import TreewiseCore

/// The name of the selected row, as text to edit. A name wider than the row goes on to a
/// next line, as the original name above it does, so the whole name is read before it is
/// approved; the row gives the field the height its name needs (`NameReviewRowLayout`).
/// Starting on a gap selects the gap.
/// Until the user types, ↑ and ↓ step to the previous and next option and put the cursor
/// at the end of its name (ADR 0064); after that, and with one option, they do what they
/// always do.
@MainActor
final class NameReviewField: NSObject, NSTextFieldDelegate {
    let field = NameReviewField.makeField()
    var onChange: (String) -> Void = { _ in }
    var onFinish: () -> Void = {}
    /// Steps to another option and gives its name; nil when the row has one option.
    var onStep: ((StepDirection) -> String?)?
    /// Whether the user typed since the field got the focus, so the text is their own.
    private(set) var hasTyped = false
    private var marks: [ColoredRange] = []
    private var lookMarks: [ColoredRange] = []

    override init() {
        super.init()
        field.delegate = self
    }

    /// A field as the overview edits a name in: without a border, and wrapping, so a name
    /// wider than the row goes on to a next line.
    static func makeField() -> GapSelectingField {
        let field = GapSelectingField(string: "")
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = false
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 0
        return field
    }

    /// Shows `text`, unless it is being typed in, with what the pattern's fields filled in
    /// their colours until the user types (ADR 0064), and a gap and a date to check, also
    /// once the user types, over them.
    func show(
        _ text: String, placeholder: String, marks: [ColoredRange], lookMarks: [ColoredRange]
    ) {
        field.placeholderString = placeholder
        if field.currentEditor() == nil, field.stringValue != text { field.stringValue = text }
        self.marks = marks
        self.lookMarks = lookMarks
        field.mark((hasTyped ? [] : marks) + lookMarks)
    }

    /// Gives the field the keyboard focus. With `selectingStem`, the name before its
    /// extension is selected, as renaming in Finder does (ADR 0138).
    func startEditing(selectingStem: Bool = false) {
        field.window?.makeFirstResponder(field)
        guard selectingStem, let editor = field.currentEditor() else { return }
        let stem = ProposedName.stem(of: field.stringValue)
        editor.selectedRange = NSRange(location: 0, length: (stem as NSString).length)
    }

    func controlTextDidChange(_ notification: Notification) {
        hasTyped = true
        field.mark(lookMarks)
        onChange(field.stringValue)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        hasTyped = false
        onFinish()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector)
        -> Bool
    {
        let direction: StepDirection
        switch selector {
        case #selector(NSResponder.moveUp(_:)): direction = .previous
        case #selector(NSResponder.moveDown(_:)): direction = .next
        default: return false
        }
        guard !hasTyped, let onStep, let name = onStep(direction) else { return false }
        // Set on the field, not typed into the editor, so it is no edit of the user's.
        field.stringValue = name
        // The cursor goes before the extension: a selection would be replaced by the
        // first key, and the marks already show what changes.
        let stem = ProposedName.stem(of: name) as NSString
        textView.selectedRange = NSRange(location: stem.length, length: 0)
        return true
    }
}

/// A field that selects a name's gap as soon as it gets the focus, by a click or by Tab,
/// so what is typed replaces the gap.
final class GapSelectingField: MarkingTextField {
    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { selectGap() }
        return became
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // A click places the cursor where it lands; the gap is chosen after that.
        selectGap()
    }

    private func selectGap() {
        guard let range = stringValue.range(of: NameTemplate.gap) else { return }
        currentEditor()?.selectedRange = NSRange(range, in: stringValue)
    }
}
