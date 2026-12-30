import SwiftUI
import TreewiseCore

/// Says that a renaming from the name overview stopped, as the Mac's overview does: how many
/// items have their new name, and what became of the rest.
struct NameReviewStoppedAlert: ViewModifier {
    /// The renaming that stopped, while that is said.
    @Binding var stopped: BatchRenameOutcome?
    /// Called once the user has read it.
    let done: () -> Void

    func body(content: Content) -> some View {
        content.alert(
            Text("\(stopped?.renamed.count ?? 0) items renamed"),
            isPresented: Binding(get: { stopped != nil }, set: { if !$0 { stopped = nil } }),
            presenting: stopped?.failure
        ) { _ in
            Button("OK", role: .cancel, action: done)
        } message: { failure in
            if let temporary = failure.leftUnderTemporaryName {
                Text(
                    "Stopped: a name could not be given. A file is left as \(temporary); Undo Rename puts it back."
                )
            } else {
                Text("Stopped: a name could not be given, and the rest stayed as it was.")
            }
        }
    }
}
