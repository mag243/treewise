import SwiftUI
import TreewiseCore

/// The row in Settings' General tab that opens `CloudTest`, only with a cloud drive among the
/// locations. Its texts are in English only: it is in a test version alone (plan M25).
struct CloudTestSettings: View {
    let lists: [CloudCatalogs.List]
    let includesHidden: Bool

    var body: some View {
        if !lists.isEmpty {
            Section {
                NavigationLink {
                    CloudTestView(lists: lists, includesHidden: includesHidden)
                } label: {
                    Text(verbatim: "Cloud Drive Test")
                }
                // The UI tests find it by it.
                .accessibilityIdentifier("cloudTest")
            } footer: {
                Text(verbatim: "Only in this test version.")
            }
        }
    }
}

/// Starts the two measurements and shows their report.
private struct CloudTestView: View {
    let lists: [CloudCatalogs.List]
    let includesHidden: Bool
    @State private var chosen: FileItem.ID?
    @State private var scope = CloudTest.Scope.drive
    private let test = CloudTest.shared

    private var list: CloudCatalogs.List? { lists.first { $0.id == chosen } ?? lists.first }

    var body: some View {
        Form {
            if let list {
                if lists.count > 1 { drives(list) }
                speed(list)
                changes(list)
            }
            if !test.report.isEmpty { report }
        }
        .navigationTitle(Text(verbatim: "Cloud Drive Test"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func drives(_ list: CloudCatalogs.List) -> some View {
        Picker(selection: Binding(get: { list.id }, set: { chosen = $0 })) {
            ForEach(lists) { Text(verbatim: $0.name).tag($0.id) }
        } label: {
            Text(verbatim: "Drive")
        }
        .disabled(test.activity != .idle)
    }

    private func speed(_ list: CloudCatalogs.List) -> some View {
        Section {
            Button {
                test.measure(list, includesHidden: includesHidden)
            } label: {
                Text(verbatim: "Scan Whole Drive")
            }
            .disabled(test.activity != .idle)
            .accessibilityIdentifier("cloudTestScan")
            Button {
                test.compareWidths(list, includesHidden: includesHidden)
            } label: {
                Text(verbatim: "Compare Speeds")
            }
            .disabled(test.activity != .idle)
            .accessibilityIdentifier("cloudTestSpeed")
            Button {
                test.explain(list, includesHidden: includesHidden)
            } label: {
                Text(verbatim: "Explain Slow Folders")
            }
            .disabled(test.activity != .idle)
            .accessibilityIdentifier("cloudTestExplain")
            if test.activity == .scanning || test.activity == .comparing {
                HStack {
                    ProgressView()
                    Text(verbatim: "\(test.count) folders…")
                    Spacer()
                    stop
                }
            }
        } header: {
            Text(verbatim: "1. Speed")
        } footer: {
            Text(
                verbatim:
                    "Scan Whole Drive reads every folder again and says how long it took. Compare Speeds does so four times, with more folders at a time. Explain Slow Folders reads the three slowest once more, alone. Keep Treewise open meanwhile."
            )
        }
    }

    private func changes(_ list: CloudCatalogs.List) -> some View {
        Section {
            Picker(selection: $scope) {
                ForEach(CloudTest.Scope.allCases) { Text(verbatim: $0.rawValue).tag($0) }
            } label: {
                Text(verbatim: "Listen to")
            }
            .disabled(test.activity != .idle)
            if test.activity == .listening {
                Button {
                    test.compare(list, includesHidden: includesHidden)
                } label: {
                    Text(verbatim: "Stop and Compare")
                }
                .accessibilityIdentifier("cloudTestCompare")
            } else {
                Button {
                    test.listen(to: list, scope: scope, includesHidden: includesHidden)
                } label: {
                    Text(verbatim: "Start Listening")
                }
                .disabled(test.activity != .idle)
                .accessibilityIdentifier("cloudTestListen")
            }
        } header: {
            Text(verbatim: "2. Changes made elsewhere")
        } footer: {
            Text(
                verbatim:
                    "Reads the drive once, then listens. Add a folder on another device, wait a minute, and choose Stop and Compare."
            )
        }
    }

    private var stop: some View {
        Button {
            test.stop()
        } label: {
            Text(verbatim: "Stop")
        }
        .buttonStyle(.borderless)
    }

    private var report: some View {
        Section {
            Button {
                UIPasteboard.general.string = test.text
            } label: {
                Text(verbatim: "Copy Report")
            }
            Text(verbatim: test.textWithNames)
                .font(.footnote.monospaced())
                .accessibilityIdentifier("cloudTestReport")
        } footer: {
            Text(verbatim: "Copy Report leaves out the names of files and folders.")
        }
    }
}
