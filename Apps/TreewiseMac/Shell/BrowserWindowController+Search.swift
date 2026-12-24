import AppKit

/// Whether the user is searching: the keyboard is in the window's search field, or in the
/// search bar below it (ADR 0202).
extension BrowserWindowController {
    /// Follows the keyboard focus of `window`.
    func followSearchField(in window: NSWindow) -> NSKeyValueObservation {
        window.observe(\.firstResponder) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.focusMoved() }
        }
    }

    /// The bar comes at once. It goes after a double-click's time, so the list does not move
    /// away under the second click of the double-click that left the field.
    private func focusMoved() {
        if isInSearchField {
            model.isInSearchField = true
        } else if model.isInSearchField {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
                guard let self, !isInSearchField else { return }
                model.isInSearchField = false
            }
        }
    }

    private var isInSearchField: Bool {
        guard var view = window?.firstResponder as? NSView else { return false }
        // A field being edited has the window's one field editor, whose delegate it is.
        if let editor = view as? NSTextView, editor.isFieldEditor,
            let field = editor.delegate as? NSView
        {
            view = field
        }
        return view === toolbarItems.searchField
            || sequence(first: view, next: \.superview).contains { $0 is SearchBar }
    }
}
