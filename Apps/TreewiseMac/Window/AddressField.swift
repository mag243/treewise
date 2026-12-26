import AppKit
import TreewiseCore
import TreewiseUI

/// The address bar's text field while something is typed: it takes the keyboard once it is in
/// a window, with its whole text selected.
final class AddressField: NSTextField {
    /// Called on ⌘↩.
    var openInTab: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.makeFirstResponder(self)
        currentEditor()?.selectAll(nil)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == KeyCode.returnKey, modifiers == .command, currentEditor() != nil {
            openInTab()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// Typing in the address bar (ADR 0208): the field and the list for below it, with the
/// abilities of Go to Folder. It starts with the path of the folder shown, and that folder
/// and those in it in the list. Return goes to the marked folder, ⌘↩ opens it in a tab;
/// Escape stops, and so does losing the keyboard.
@MainActor
final class AddressTyping: NSObject, NSTextFieldDelegate {
    let field: AddressField
    let results: FolderResults

    private let model: GoToFolderModel
    private let folder: FileItem.ID
    /// What the field starts with; empty for This Mac, which has no path.
    private let start: String
    /// Called with the folder chosen and whether it opens in a new tab.
    private let open: (FileItem.ID, Bool) -> Void
    private let done: () -> Void
    private var hasEnded = false

    /// Typing from `folder`, the one shown; `done` is called once, when it ends.
    init(
        model: GoToFolderModel, folder: FileItem.ID,
        open: @escaping (FileItem.ID, Bool) -> Void, done: @escaping () -> Void
    ) {
        self.model = model
        self.folder = folder
        self.open = open
        self.done = done
        let path = folder.shownPath
        start = path.hasPrefix("/") ? path : ""
        field = AddressField(string: start)
        results = FolderResults(model: model)
        super.init()
        field.bezelStyle = .roundedBezel
        field.placeholderString = String(localized: "Address")
        field.setAccessibilityLabel(String(localized: "Address"))
        field.setAccessibilityIdentifier("addressField")
        field.lineBreakMode = .byTruncatingHead
        field.delegate = self
        field.openInTab = { [weak self] in self?.goToMarked(inTab: true) }
        results.setAccessibilityIdentifier("addressResults")
        // The folder shown is there, also where no path leads to it, as inside an archive.
        results.isOpen = { [model, start] in !model.foundNothing || model.text != start }
        results.list.onClick = { [weak self] row, event in
            self?.go(to: row.id, inTab: event?.modifierFlags.contains(.command) == true)
        }
        model.text = start
        results.follow()
        Task { [model] in
            await model.prepare()
            await model.leaveOutGone()
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        model.text = field.stringValue
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        // A press in the list is for the list, whose click ends the typing itself.
        if !isPressInList { end() }
    }

    private var isPressInList: Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDown,
            event.window === results.window
        else { return false }
        return results.bounds.contains(results.convert(event.locationInWindow, from: nil))
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector)
        -> Bool
    {
        switch command {
        case #selector(NSResponder.insertNewline(_:)): goToMarked(inTab: false)
        case #selector(NSResponder.cancelOperation(_:)): end()
        default: return model.take(command, in: field)
        }
        return true
    }

    private func goToMarked(inTab: Bool) {
        Task {
            if let row = await model.chosenRow() {
                go(to: row.id, inTab: inTab)
            } else if model.text == start {
                end()
            }
        }
    }

    private func go(to target: FileItem.ID, inTab: Bool) {
        guard !hasEnded else { return }
        end()
        if inTab || target != folder { open(target, inTab) }
    }

    private func end() {
        guard !hasEnded else { return }
        hasEnded = true
        model.stop()
        done()
    }
}
