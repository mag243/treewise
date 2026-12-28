import SwiftUI
import TreewiseUI

/// Whether folders with a name pattern and folders that follow a template have a mark, each
/// with a switch of its own, as on the Mac (ADR 0210).
struct FolderMarkSettings: View {
    @Bindable var settings: BrowserSettings

    var body: some View {
        Section {
            Toggle("Show a mark on folders with a name pattern", isOn: $settings.marksNamePatterns)
                // The UI tests find it by it.
                .accessibilityIdentifier("marksNamePatterns")
            Toggle("Show a mark on folders that follow a template", isOn: $settings.marksTemplates)
                // The UI tests find it by it.
                .accessibilityIdentifier("marksTemplates")
        }
    }
}
