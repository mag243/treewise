import SwiftUI
import TreewiseCore

/// Starts `CloudPackageTest` and shows its report right below, in a test version (plan M25).
struct CloudPackageTestView: View {
    let lists: [CloudCatalogs.List]
    @State private var chosen: FileItem.ID?
    private let test = CloudTest.shared

    private var list: CloudCatalogs.List? { lists.first { $0.id == chosen } ?? lists.first }

    var body: some View {
        Form {
            if let list { start(list) }
            CloudTestReport()
        }
        .navigationTitle(Text(verbatim: "Cloud Package Test"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func start(_ list: CloudCatalogs.List) -> some View {
        Section {
            if lists.count > 1 {
                Picker(selection: Binding(get: { list.id }, set: { chosen = $0 })) {
                    ForEach(lists) { Text(verbatim: $0.name).tag($0.id) }
                } label: {
                    Text(verbatim: "Drive")
                }
                .disabled(test.activity != .idle)
            }
            Button {
                test.findWhatCopies(list)
            } label: {
                Text(verbatim: "Find What Makes Copies")
            }
            .disabled(test.activity != .idle)
            .accessibilityIdentifier("cloudTestPackages")
            if test.activity == .steps {
                HStack {
                    ProgressView()
                    Text(verbatim: "\(test.count) of \(CloudPackageTest.stepCount) steps…")
                    Spacer()
                    Button {
                        test.stop()
                    } label: {
                        Text(verbatim: "Stop")
                    }
                    .buttonStyle(.borderless)
                }
            }
        } footer: {
            Text(
                verbatim:
                    "Make a folder “\(CloudPackageTest.folderName)” at the top of the drive, with a copy of one package in it. This reads only that folder, in \(CloudPackageTest.stepCount) steps, and waits after each for copies to appear: about three minutes. Keep Treewise open meanwhile."
            )
        }
    }
}

/// The report of `CloudTest` with a button that copies it, once there is one.
struct CloudTestReport: View {
    private let test = CloudTest.shared

    var body: some View {
        if !test.report.isEmpty {
            Section {
                Button {
                    UIPasteboard.general.string = test.text
                } label: {
                    Text(verbatim: "Copy Report")
                }
                Text(verbatim: test.text)
                    .font(.footnote.monospaced())
                    .accessibilityIdentifier("cloudTestReport")
            }
        }
    }
}
