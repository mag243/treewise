import AppKit

/// Completing the fields of a folder's name while it is edited in the tree (ADR 0156), with
/// the fields Insert Field offers for that folder.
extension TemplateTreeEditor {
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField,
            let editor = field.currentEditor() as? NSTextView
        else { return }
        editsRoot = (outline.item(atRow: outline.row(for: field)) as? Node)?.path.isEmpty ?? true
        completer.textChanged(in: editor)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector)
        -> Bool
    {
        completer.handle(selector, in: textView)
    }
}
