import SwiftUI
import UIKit

/// The text field in Go to Folder's field (ADR 0213), in UIKit, as SwiftUI's own gives ↑ and
/// ↓ to nobody: they mark a folder, Return opens it and Esc leaves the field.
struct GoToFolderTextField: UIViewRepresentable {
    @Binding var text: String
    /// Whether it has the keyboard; setting it gives or takes the keyboard.
    @Binding var isInUse: Bool
    let moveMark: (Int) -> Void
    let open: () -> Void
    let cancel: () -> Void

    func makeUIView(context: Context) -> KeyedField {
        let field = KeyedField()
        field.placeholder = String(localized: "Go to Folder")
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.returnKeyType = .go
        field.delegate = context.coordinator
        field.addTarget(
            context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentHuggingPriority(.required, for: .vertical)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The UI tests find it by it.
        field.accessibilityIdentifier = "goToFolderField"
        return field
    }

    func updateUIView(_ field: KeyedField, context: Context) {
        context.coordinator.parent = self
        field.moveMark = moveMark
        field.cancel = cancel
        if field.text != text { field.text = text }
        guard field.isFirstResponder != isInUse else { return }
        // After this update, as taking the keyboard changes what the view shows.
        DispatchQueue.main.async { [coordinator = context.coordinator] in
            guard field.isFirstResponder != coordinator.parent.isInUse else { return }
            if coordinator.parent.isInUse {
                field.becomeFirstResponder()
            } else {
                field.resignFirstResponder()
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: GoToFolderTextField

        init(parent: GoToFolderTextField) { self.parent = parent }

        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.isInUse = true }

        func textFieldDidEndEditing(_ field: UITextField) { parent.isInUse = false }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.open()
            return false
        }
    }

    /// A text field that answers the list's keys.
    final class KeyedField: UITextField {
        var moveMark: ((Int) -> Void)?
        var cancel: (() -> Void)?

        override var keyCommands: [UIKeyCommand]? {
            let commands = [
                UIKeyCommand(
                    input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(up)),
                UIKeyCommand(
                    input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(down)),
                UIKeyCommand(
                    input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(leave)),
            ]
            for command in commands { command.wantsPriorityOverSystemBehavior = true }
            return commands
        }

        @objc private func up() { moveMark?(-1) }
        @objc private func down() { moveMark?(1) }
        @objc private func leave() { cancel?() }
    }
}
