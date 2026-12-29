import AppKit
import TreewiseCore

/// Renaming in a list or the icon view: the name's field becomes editable with the full
/// name, the part before its extension selected, as in Finder, also when the list hides
/// extensions (ADR 0023, ADR 0109). Return commits, Escape cancels, and ⌥Esc or F5 asks
/// the add-ons for proposals (ADR 0066). The list and the icon view each have one.
@MainActor
final class NameFieldRenamer: NSObject, NameFieldEditing {
    /// The item being renamed, while its field is edited.
    private(set) var renaming: FileItem?
    private weak var field: NSTextField?
    /// Brings the view up to date, as it asked to while a name was being typed.
    private var held: (@MainActor @Sendable () -> Void)?
    private let actions: () -> FileTableActions?
    private let shownName: (FileItem) -> String
    /// The view that has the focus back when the rename ends.
    private let home: () -> NSView?
    /// Whether the field stops being selectable when the rename ends, as a tile's name.
    private let unselectableAfter: Bool

    init(
        actions: @escaping () -> FileTableActions?, shownName: @escaping (FileItem) -> String,
        home: @escaping () -> NSView?, unselectableAfter: Bool = false
    ) {
        self.actions = actions
        self.shownName = shownName
        self.home = home
        self.unselectableAfter = unselectableAfter
    }

    /// Starts renaming `item` in `field`; with `suggests`, the add-ons' proposals show.
    func begin(_ item: FileItem, in field: NSTextField, suggests: Bool) {
        renaming = item
        self.field = field
        field.isEditable = true
        field.delegate = self
        field.stringValue = item.name
        field.window?.makeFirstResponder(field)
        // The stem is selected, so typing keeps the extension (ADR 0109).
        let stem = FileName.stem(of: item.name, kind: item.kind) as NSString
        field.currentEditor()?.selectedRange = NSRange(location: 0, length: stem.length)
        NameSpelling.check(field, actions()?.checksSpelling() ?? false)
        if suggests { actions()?.suggestName(item, field) }
    }

    /// Whether `update`, which shows `items` in the view, waits until the name being typed is
    /// done: loading the view again takes the field away, with half a name in it. It does not
    /// wait for another folder or another rename, which end this one with the name as it is,
    /// nor when the item is gone, which drops the name.
    func holds(
        showing items: [FileItem], ofSameFolder isSameFolder: Bool, startsRename: Bool,
        _ update: @escaping @MainActor @Sendable () -> Void
    ) -> Bool {
        guard let item = renaming else { return false }
        held = nil
        if !isSameFolder || startsRename {
            leaveField()
        } else if !items.contains(where: { $0.id == item.id }) {
            renaming = nil
            leaveField()
        } else {
            held = update
        }
        return held != nil
    }

    private func leaveField() {
        field?.window?.makeFirstResponder(home())
    }

    private func bringUpToDate() {
        guard let update = held else { return }
        held = nil
        // After the field has let go of the focus.
        DispatchQueue.main.async(execute: update)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
        -> Bool
    {
        // ⌥Esc and F5, the keys macOS completes text with, ask for proposals.
        if commandSelector == #selector(NSTextView.complete(_:)), let item = renaming,
            let field = control as? NSTextField
        {
            actions()?.suggestName(item, field)
            return true
        }
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)), let item = renaming
        else { return false }
        (control as? NSTextField)?.stringValue = shownName(item)
        renaming = nil
        control.window?.makeFirstResponder(home())
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        NameSpelling.stop(after: notification)
        guard let field = notification.object as? NSTextField else { return }
        field.isEditable = false
        if unselectableAfter { field.isSelectable = false }
        defer {
            renaming = nil
            bringUpToDate()
        }
        guard let item = renaming else { return }
        let name = field.stringValue
        if name != item.name {
            actions()?.rename(item, name)
        } else {
            field.stringValue = shownName(item)
        }
        let home = home()
        home?.window?.makeFirstResponder(home)
    }
}
