import AppKit
import TreewiseUI

/// The keys every field on this model has: Go to Folder's, the address bar's and that of the
/// window that chooses a folder (ADR 0208).
extension GoToFolderModel {
    /// Marks the next or the previous folder on ↓ and ↑, and on ⇥ fills the marked one into a
    /// path in `field`. Returns whether the key was one of these.
    func take(_ command: Selector, in field: NSTextField) -> Bool {
        switch command {
        case #selector(NSResponder.moveDown(_:)): moveMark(by: 1)
        case #selector(NSResponder.moveUp(_:)): moveMark(by: -1)
        case #selector(NSResponder.insertTab(_:)) where query.isPath:
            Task { await fillInMarked(in: field) }
        default: return false
        }
        return true
    }

    private func fillInMarked(in field: NSTextField) async {
        guard await chosenRow() != nil, fillInMarked() else { return }
        field.stringValue = text
        field.currentEditor()?.selectedRange = NSRange(
            location: (text as NSString).length, length: 0)
    }
}
