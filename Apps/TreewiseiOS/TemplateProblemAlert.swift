import SwiftUI

/// Says why a change to a template was not taken.
struct TemplateProblemAlert: ViewModifier {
    /// The reason, while it is shown.
    @Binding var problem: String?

    func body(content: Content) -> some View {
        content.alert(
            problem ?? "",
            isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        }
    }
}
