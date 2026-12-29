import SwiftUI
import TreewiseCore

/// How far the lists of the cloud drives' folders are (ADR 0218), in Settings' General tab:
/// to read only, and only with a cloud drive among the locations.
struct CloudSearchSettings: View {
    let lists: [CloudCatalogs.List]

    var body: some View {
        if !lists.isEmpty {
            Section {
                ForEach(lists) { CloudSearchRow(list: $0) }
            } header: {
                Text("Cloud Drive Search")
            } footer: {
                if DeviceKind.isPhone {
                    Text(
                        "Treewise keeps a list of your cloud drives’ folders on this iPhone, so searching them is quick."
                    )
                } else {
                    Text(
                        "Treewise keeps a list of your cloud drives’ folders on this iPad, so searching them is quick."
                    )
                }
            }
        }
    }
}

/// One drive, which counts along while its folders are read.
private struct CloudSearchRow: View {
    /// How often it looks how far the list is.
    private static let interval = Duration.seconds(1)

    let list: CloudCatalogs.List
    @State private var progress: FolderCatalog.Progress?

    var body: some View {
        LabeledContent {
            if let progress { Text(verbatim: Self.text(of: progress)) }
        } label: {
            Text(verbatim: list.name)
        }
        // The UI tests find it by it.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cloudList-\(list.name)")
        .task {
            while !Task.isCancelled {
                progress = await list.catalog.progress
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    private static func text(of progress: FolderCatalog.Progress) -> String {
        let count = progress.folders
        if progress.isReading { return String(localized: "\(count) folders, still reading…") }
        guard progress.hasStarted else { return String(localized: "Starts when you search") }
        if progress.isFull { return String(localized: "The first \(count) folders") }
        // A reading the system cut off goes on at the next search.
        guard let date = progress.endedAt else { return String(localized: "\(count) folders") }
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        let time = date.formatted(.dateTime.hour().minute())
        return String(
            localized: "\(count) folders, \(day) at \(time)",
            comment: "How many folders were read, and the day and the time when that ended")
    }
}
