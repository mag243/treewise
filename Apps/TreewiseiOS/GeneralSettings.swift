import SwiftUI
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// Settings' General tab (ADR 0143, ADR 0144): syncing settings through the cloud drives,
/// the drives taking part, and the changes another device replaced; at its end the sample
/// files, while they are offered (ADR 0178).
struct GeneralSettings: View {
    let settings: BrowserSettings
    let cloudLists: [CloudCatalogs.List]
    /// Adds the sample files; `nil` while they are not offered.
    let addSamples: (() -> Void)?
    /// How far a drive stands in from the switch it belongs to, and the space between the
    /// lines beneath them.
    private static let driveIndent: CGFloat = 16
    private static let footSpacing: CGFloat = 6

    @State private var isReviewing = false
    /// The drive the user asked to start syncing in from here, while it asks to go on.
    @State private var starting: IPadSync.Drive?

    var body: some View {
        Form {
            FileIconSettings(settings: settings)
            FolderMarkSettings(settings: settings)
            RecentFoldersSettings(settings: settings)
            CloudSearchSettings(lists: cloudLists)
            CloudTestSettings(
                lists: cloudLists, includesHidden: settings.showsHiddenFiles)
            Section {
                Toggle(
                    "Sync settings through cloud drives",
                    isOn: Binding(
                        get: { settings.syncsSettings },
                        set: { isOn in Task { await IPadSync.controller?.setSyncing(isOn) } })
                )
                // The UI tests find it by it.
                .accessibilityIdentifier("syncsSettings")
                if showsDrives {
                    drives.padding(.leading, Self.driveIndent)
                }
            } footer: {
                VStack(alignment: .leading, spacing: Self.footSpacing) {
                    Text(
                        "Keeps your patterns, templates and folder settings the same on all your devices, through a hidden folder on your cloud drives."
                    )
                    if showsDrives {
                        Text(
                            "Turn a drive off to keep Treewise’s settings out of it on this device. Your files stay as they are."
                        )
                    }
                }
            }
            if let controller = IPadSync.controller, !controller.replaced.isEmpty {
                Section {
                    Button("Replaced by another device: \(controller.replaced.count)") {
                        isReviewing = true
                    }
                }
            }
            if let addSamples {
                Section {
                    Button("Add Sample Files", action: addSamples)
                        // The UI tests find it by it.
                        .accessibilityIdentifier("addSampleFiles")
                } footer: {
                    Text(
                        "Adds a location with made-up documents and photos to try Treewise with. They are kept in the folder Treewise in the Files app."
                    )
                }
            }
        }
        .navigationTitle(Text("General"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            DeviceKind.isPhone
                ? Text("Start Syncing from This iPhone?") : Text("Start Syncing from This iPad?"),
            isPresented: Binding(get: { starting != nil }, set: { if !$0 { starting = nil } }),
            presenting: starting
        ) { drive in
            Button("Cancel", role: .cancel) {}
            Button("Create Folder") {
                Task { await IPadSync.startHere(drive.folder, settings: settings) }
            }
        } message: { _ in
            Self.whyAVisibleFolder
        }
        .sheet(isPresented: $isReviewing) {
            if let controller = IPadSync.controller {
                SyncReplacedList(controller: controller, settings: settings)
            }
        }
    }

    /// Says before syncing starts here why a folder will show in the drive.
    private static var whyAVisibleFolder: Text {
        if DeviceKind.isPhone {
            Text(
                "On an iPhone, a cloud drive’s app may not keep a hidden folder, so Treewise creates a folder named treewise.settings you can see in the drive. A Mac that syncs this drive later uses it too."
            )
        } else {
            Text(
                "On an iPad, a cloud drive’s app may not keep a hidden folder, so Treewise creates a folder named treewise.settings you can see in the drive. A Mac that syncs this drive later uses it too."
            )
        }
    }

    /// Whether the drives show beneath the switch they belong to: while it is on.
    private var showsDrives: Bool {
        settings.syncsSettings && !IPadSync.cloudLocations.isEmpty
    }

    /// The cloud drives, each with whether this device syncs the settings through it.
    private var drives: some View {
        ForEach(IPadSync.cloudLocations) { drive in
            if drive.isRoot, let problem = IPadSync.problem(of: drive.folder) {
                waiting(drive, problem: problem)
            } else if drive.isRoot {
                Toggle(
                    drive.name,
                    isOn: Binding(
                        get: { !settings.syncLeavesOut.contains(drive.folder.path) },
                        set: { takesPart in
                            Task {
                                await IPadSync.setTakesPart(
                                    takesPart, drive.folder, settings: settings)
                            }
                        }))
            } else {
                VStack(alignment: .leading) {
                    Text(verbatim: drive.name)
                    Text("A folder inside a drive: add the drive itself to sync it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A drive this device does not sync in: why, and how to start.
    private func waiting(_ drive: IPadSync.Drive, problem: SyncFolder.Problem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: drive.name)
            switch problem {
            case .notStarted:
                Text("Starts once Treewise on a Mac syncs this drive.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    starting = drive
                } label: {
                    DeviceKind.isPhone
                        ? Text("Start Syncing from This iPhone")
                        : Text("Start Syncing from This iPad")
                }
                .buttonStyle(.borderless)
            case .renamed:
                Text("The drive renamed Treewise’s folder, so this device does not sync in it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Forgets the folders Go to Folder shows as recent (ADR 0213).
private struct RecentFoldersSettings: View {
    let settings: BrowserSettings

    var body: some View {
        Section {
            // The whole row is the button, so a tap beside the word counts too.
            Button {
                settings.recentFolders.clear()
            } label: {
                HStack {
                    Text("Recent folders").foregroundStyle(Color.primary)
                    Spacer()
                    Text("Clear")
                }
            }
            .disabled(settings.recentFolders.folders.isEmpty)
            // The UI tests find it by it.
            .accessibilityIdentifier("clearRecentFolders")
        } footer: {
            Text("Go to Folder shows the folders you opened last.")
        }
    }
}

/// The changes of this device's another device's replaced, with Restore (ADR 0144).
struct SyncReplacedList: View {
    let controller: SyncController
    let settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(controller.replaced) { entry in
                    row(entry)
                }
                Section {
                } footer: {
                    Text("Kept for 30 days on this device.")
                }
            }
            .navigationTitle(Text("Replaced Changes"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") {
                        Task { await controller.clearReplaced() }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func row(_ entry: SyncConflictStore.Entry) -> some View {
        let text = SyncConflictText(entry, names: name(of:))
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "\(text.title) · \(text.part)").font(.headline)
            Text(
                verbatim: [
                    entry.byDevice,
                    entry.conflict.winner.changedAt.formatted(date: .abbreviated, time: .shortened),
                ].compactMap { $0 }.joined(separator: " · ")
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            Text("Yours: \(text.yours)   Now: \(text.now)")
            Button("Restore") { Task { await controller.restore(entry) } }
                .buttonStyle(.borderless)
        }
    }

    private func name(of element: SyncElement) -> String? {
        switch element {
        case .pattern(let id): settings.savedPatterns.patterns.first { $0.id == id }?.name
        case .template(let id): NameServices.templateList.templates.first { $0.id == id }?.name
        default: nil
        }
    }
}
