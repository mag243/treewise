import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// Settings' General pane: where folders open, the start folder, and how the list
/// shows items (ADR 0022, ADR 0023), checking for updates (ADR 0032), the way to change
/// shortcuts (ADR 0029), and syncing settings through the cloud drives with its safety net
/// (ADR 0144). Changes apply at once.
@MainActor
final class SettingsGeneralPane: NSViewController {
    /// The Keyboard pane of System Settings, where App Shortcuts live (ADR 0029).
    private static let keyboardSettings = URL(
        string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
    private static let placements: [OpenPlacement] = [.samePane, .otherPane]
    private static let densities: [RowDensity] = [.small, .medium, .large]
    /// The width Hide Folder takes beside its note.
    private static let hideButtonRoom: CGFloat = 110

    private let settings: BrowserSettings
    private let updater: AppUpdater
    private let sync: SyncController
    private lazy var placement = SettingsForm.popUp(
        [String(localized: "This side"), String(localized: "The other side")],
        accessibilityLabel: "Double-click opens folders in"
    ) { [settings] in settings.doubleClickOpensIn = Self.placements[$0] }
    private let startFolder = NSTextField(labelWithString: "")
    private lazy var homeButton = SettingsForm.button("Home") { [settings] in
        settings.startFolder = nil
    }
    private lazy var clearRecent = SettingsForm.button("Clear") { [settings] in
        settings.recentFolders.clear()
    }
    private lazy var hiddenFiles = SettingsForm.checkbox("Show hidden files") { [settings] in
        settings.showsHiddenFiles = $0
    }
    private lazy var extensions = SettingsForm.checkbox("Show file extensions") { [settings] in
        settings.showsExtensions = $0
    }
    private lazy var expandsSidebar = SettingsForm.checkbox(
        "Expand sidebar to open folder"
    ) { [settings] in settings.expandsSidebarToOpenFolder = $0 }
    private lazy var marksPatterns = SettingsForm.checkbox(
        "Show a mark on folders with a name pattern"
    ) { [settings] in settings.marksNamePatterns = $0 }
    private lazy var marksTemplates = SettingsForm.checkbox(
        "Show a mark on folders that follow a template"
    ) { [settings] in settings.marksTemplates = $0 }
    private lazy var rowSize = SettingsForm.popUp(
        [String(localized: "Small"), String(localized: "Medium"), String(localized: "Large")],
        accessibilityLabel: "Row size"
    ) { [settings] in settings.rowDensity = Self.densities[$0] }
    private lazy var syncs = SettingsForm.checkbox(
        "Sync settings through cloud drives"
    ) { [sync] in Self.setSyncing($0, in: sync) }
    private let replacedCount = NSTextField(labelWithString: "")
    /// The row of `replacedLine`, hidden whole while nothing was replaced, so it takes no room.
    private var replacedRow: NSGridRow?
    private let renamedNote = NSTextField(wrappingLabelWithString: "")
    private let unreadableNote = NSTextField(wrappingLabelWithString: "")
    private let visibleNote = NSTextField(wrappingLabelWithString: "")
    private lazy var visibleLine: NSStackView = {
        let hide = SettingsForm.button("Hide Folder") { [weak self] in self?.askToHideFolder() }
        return Self.line([visibleNote, hide])
    }()
    /// The row of `visibleLine`, shown only when a drive uses the visible sync folder.
    private var visibleRow: NSGridRow?
    /// The row of `renamedNote`, shown only when a drive renamed Treewise's folder.
    private var renamedRow: NSGridRow?
    /// The row of `unreadableNote`, shown only when another device's sync file cannot be
    /// read, so its changes do not arrive.
    private var unreadableRow: NSGridRow?
    private lazy var replacedLine: NSStackView = {
        let review = SettingsForm.button("Review…") { [weak self] in self?.reviewReplaced() }
        return Self.line([replacedCount, review])
    }()
    private lazy var updates = SettingsForm.checkbox(
        "Check for updates automatically"
    ) { [updater] in updater.checksAutomatically = $0 }

    private let testVersions = TestVersionsRow()

    init(
        settings: BrowserSettings, updater: AppUpdater, sync: SyncController
    ) {
        self.settings = settings
        self.updater = updater
        self.sync = sync
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let form = SettingsForm()
        form.row("Double-click opens folders in:", placement)
        startFolder.textColor = .secondaryLabelColor
        let choose = SettingsForm.button("Choose…") { [weak self] in self?.chooseStartFolder() }
        choose.setAccessibilityIdentifier("chooseStartFolder")
        form.row("New windows open at:", Self.line([startFolder, choose, homeButton]))
        form.row("Recent folders:", clearRecent)
        form.note(
            "Go to Folder shows the folders you opened last.", width: SettingsForm.noteWidth)
        form.group()
        form.row(nil, hiddenFiles)
        form.row(nil, extensions)
        form.row(nil, expandsSidebar)
        form.row(nil, marksPatterns)
        form.row(nil, marksTemplates)
        form.group()
        form.row("Row size:", rowSize)
        form.group()
        updates.isEnabled = updater.isRunning
        form.row(nil, updates)
        testVersions.add(to: form)
        testVersions.onResize = { [weak self] in
            guard let self else { return }
            SettingsList.fit(self)
        }
        form.group()
        addSyncRows(to: form)
        form.group()
        let customize = SettingsForm.button("Customize…") {
            if let url = Self.keyboardSettings { NSWorkspace.shared.open(url) }
        }
        form.row("Keyboard shortcuts:", customize)
        form.note(
            "In Keyboard Shortcuts, choose App Shortcuts, add Treewise and type the name of a menu item as the menu shows it.",
            width: SettingsForm.noteWidth)
        view = form.pane(width: SettingsWindow.paneSize.width)
        Observing.follow(self) { $0.update() }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        testVersions.show()
    }

    private func update() {
        placement.selectItem(at: Self.placements.firstIndex(of: settings.doubleClickOpensIn) ?? 0)
        startFolder.stringValue = startFolderName
        homeButton.isEnabled = settings.startFolder != nil
        clearRecent.isEnabled = !settings.recentFolders.folders.isEmpty
        hiddenFiles.state = settings.showsHiddenFiles ? .on : .off
        extensions.state = settings.showsExtensions ? .on : .off
        expandsSidebar.state = settings.expandsSidebarToOpenFolder ? .on : .off
        marksPatterns.state = settings.marksNamePatterns ? .on : .off
        marksTemplates.state = settings.marksTemplates ? .on : .off
        rowSize.selectItem(at: Self.densities.firstIndex(of: settings.rowDensity) ?? 0)
        updates.state = updater.checksAutomatically ? .on : .off
        syncs.state = settings.syncsSettings ? .on : .off
        let replaced = sync.replaced.count
        replacedRow?.isHidden = replaced == 0
        let renamed = sync.driveProblems.filter { $0.value == .renamed }.keys
            .map { URL(filePath: $0).lastPathComponent }.sorted()
        renamedRow?.isHidden = renamed.isEmpty
        let visible = sync.visibleDrives.map { URL(filePath: $0).lastPathComponent }.sorted()
        visibleRow?.isHidden = visible.isEmpty
        visibleNote.stringValue = String(
            localized:
                "\(visible.formatted(.list(type: .and))) uses a visible treewise.settings folder, made from an iPad."
        )
        renamedNote.stringValue = String(
            localized:
                "Not syncing in \(renamed.formatted(.list(type: .and))): the drive renamed Treewise’s folder."
        )
        showUnreadable()
        replacedCount.stringValue = String(
            localized: "Replaced by another device: \(replaced)")
        // Rows that show only at times change what the pane holds.
        SettingsList.fit(self)
    }

    /// Says which devices' sync files cannot be read, a device never read as "another
    /// device".
    private func showUnreadable() {
        let devices = sync.unreadableDevices
        unreadableRow?.isHidden = devices.isEmpty
        var names = devices.compactMap { $0 }
        if devices.contains(nil) { names.append(String(localized: "another device")) }
        unreadableNote.stringValue = String(
            localized:
                "Can’t read the sync file of \(names.formatted(.list(type: .and))), so changes made there don’t arrive here."
        )
    }

    /// Sync, with what it keeps and where, and the rows that show only when something is
    /// wrong.
    private func addSyncRows(to form: SettingsForm) {
        form.row("Sync:", syncs)
        form.note(
            "Keeps your patterns, templates and folder settings the same on all your devices, through a hidden folder on your cloud drives.",
            width: SettingsForm.noteWidth)
        replacedRow = form.row(nil, replacedLine)
        renamedNote.textColor = .secondaryLabelColor
        renamedNote.preferredMaxLayoutWidth = SettingsForm.noteWidth
        renamedRow = form.row(nil, renamedNote)
        unreadableNote.textColor = .secondaryLabelColor
        unreadableNote.preferredMaxLayoutWidth = SettingsForm.noteWidth
        unreadableRow = form.row(nil, unreadableNote)
        visibleNote.textColor = .secondaryLabelColor
        visibleNote.preferredMaxLayoutWidth = SettingsForm.noteWidth - Self.hideButtonRoom
        visibleRow = form.row(nil, visibleLine)
    }

    private static func setSyncing(_ isOn: Bool, in sync: SyncController) {
        Task { await sync.setSyncing(isOn) }
    }

    /// Hide Folder: asks, then renames each visible sync folder to the hidden one (ADR 0144).
    private func askToHideFolder() {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Hide the treewise.settings folder?")
        alert.informativeText = String(
            localized:
                "Treewise renames it .treewise.settings. Your iPad and other devices go on syncing in it."
        )
        alert.addButton(withTitle: String(localized: "Hide Folder"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [sync] response in
            guard response == .alertFirstButtonReturn else { return }
            Task { @MainActor in
                for drive in sync.visibleDrives { try? await sync.hideFolder(in: drive) }
            }
        }
    }

    /// The safety net's list with Restore, as a sheet (ADR 0144).
    private func reviewReplaced() {
        presentAsSheet(SyncReplacedSheet(sync: sync, settings: settings))
    }

    private static func line(_ views: [NSView]) -> NSStackView {
        let line = NSStackView(views: views)
        line.alignment = .firstBaseline
        return line
    }

    private var startFolderName: String {
        guard let folder = settings.startFolder else { return String(localized: "Home") }
        return folder.urlShownInFinder.lastPathComponent
    }

    /// Asks for a folder; one outside the folders Treewise may use is refused (ADR 0019).
    private func chooseStartFolder() {
        guard let window = view.window else { return }
        FolderChooser(
            title: String(localized: "Choose Where New Windows Open"),
            button: String(localized: "Choose"),
            start: settings.startFolder ?? FileItem.ID(LaunchOptions.homeFolder.path)
        ).present(on: window) { [weak self] in self?.useStartFolder($0, in: window) }
    }

    private func useStartFolder(_ id: FileItem.ID, in window: NSWindow) {
        guard LocalFileSystem(locations: LaunchOptions.locations).isInsideBoundary(id) else {
            let alert = NSAlert()
            alert.messageText = FailureMessage.text(
                for: .outsideBoundary(id), locale: .autoupdatingCurrent)
            alert.beginSheetModal(for: window)
            return
        }
        settings.startFolder = id
    }
}
