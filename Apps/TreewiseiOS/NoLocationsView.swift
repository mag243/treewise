import SwiftUI
import TreewiseCore
import TreewiseUI
import UniformTypeIdentifiers

/// What the app shows before a folder is added: that Treewise shows the folders it is
/// given, and that one top folder is enough (ADR 0111); and the sample files to try it
/// with, for a device without files (ADR 0178).
struct NoLocationsView: View {
    /// The widest the explanation is set, so it wraps into lines that read well on a wide
    /// screen (ADR 0115).
    private static let readableWidth: CGFloat = 480

    let addLocation: () -> Void
    /// Adds the sample files; `nil` while they are not offered.
    let addSamples: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label("Add a Location", systemImage: "folder.badge.plus")
        } description: {
            Group {
                if DeviceKind.isPhone {
                    Text(
                        "Treewise shows the folders you give it. Add the top of iCloud Drive, On My iPhone or a drive: everything below it comes along, so once is enough."
                    )
                } else {
                    Text(
                        "Treewise shows the folders you give it. Add the top of iCloud Drive, On My iPad or a drive: everything below it comes along, so once is enough."
                    )
                }
            }
            .frame(maxWidth: Self.readableWidth)
        } actions: {
            Button("Add Location", action: addLocation)
                .buttonStyle(.borderedProminent)
            if let addSamples {
                Button("Try with Sample Files", action: addSamples)
                    .buttonStyle(.bordered)
                    // The UI tests find it by it.
                    .accessibilityIdentifier("trySampleFiles")
            }
        }
    }
}
