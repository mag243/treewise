import AppKit
import TreewiseUI

/// Go to Folder's field at the top of the window that chooses a folder (ADR 0204): a click,
/// an arrow or a letter opens its list.
@MainActor
final class ChooserField: NSSearchField, NSSearchFieldDelegate {
    private let model: FolderChooserModel
    /// Called on Return, and on Escape while the list is closed.
    var confirm: () -> Void = {}
    var cancel: () -> Void = {}

    init(model: FolderChooserModel) {
        self.model = model
        super.init(frame: .zero)
        placeholderString = String(localized: "Go to Folder")
        setAccessibilityLabel(String(localized: "Go to Folder"))
        setAccessibilityIdentifier("folderChooserField")
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Follows the model, which empties the field when its list closes.
    func follow() {
        Observing.follow(self) { field in
            let text = field.model.field.text
            if field.stringValue != text { field.stringValue = text }
        }
    }

    override func mouseDown(with event: NSEvent) {
        model.openField()
        super.mouseDown(with: event)
    }

    func controlTextDidChange(_ notification: Notification) {
        model.openField()
        model.field.text = stringValue
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        model.closeField()
    }

    func control(
        _ control: NSControl, textView: NSTextView, doCommandBy command: Selector
    ) -> Bool {
        let isAtEnd = textView.selectedRange().location == (textView.string as NSString).length
        let hasMark = model.isFieldOpen && model.field.markedRow != nil
        switch command {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)),
            #selector(NSResponder.insertTab(_:)) where model.field.query.isPath:
            model.openField()
            return model.field.take(command, in: self)
        case #selector(NSResponder.moveRight(_:)) where hasMark && isAtEnd,
            #selector(NSResponder.insertTab(_:)) where hasMark:
            Task { await model.showMarked() }
        case #selector(NSResponder.insertNewline(_:)): confirm()
        case #selector(NSResponder.cancelOperation(_:)):
            if model.isFieldOpen { model.closeField() } else { cancel() }
        default: return false
        }
        return true
    }
}
