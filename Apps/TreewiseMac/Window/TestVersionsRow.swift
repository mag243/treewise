import AppKit
import TreewiseFileSystem

/// Receive test versions in Settings › General, with Restore Settings… (ADR 0201). It shows
/// while it is on, or once ⌥ was held as the tab opened, so nobody gets one by chance.
@MainActor
final class TestVersionsRow {
    private lazy var receives = SettingsForm.checkbox("Receive test versions") { [weak self] in
        self?.change(to: $0)
    }
    private lazy var restore = SettingsForm.button("Restore Settings…") { [weak self] in
        self?.askToRestore()
    }
    private var rows: [NSGridRow] = []
    private var restoreRow: NSGridRow?
    /// Runs when rows came or went, so the pane can take its new height.
    var onResize: () -> Void = {}
    private var isAsked = false
    /// The Settings window, asked when it is needed: as the tab is about to show, its views
    /// are in no window yet.
    private var window: NSWindow? { receives.window }

    /// Adds the rows to `form`, hidden until `show()` says otherwise.
    func add(to form: SettingsForm) {
        form.group()
        receives.setAccessibilityIdentifier("receivesTestVersions")
        restore.setAccessibilityIdentifier("restoreSettings")
        rows.append(form.row("Test versions:", receives))
        form.note(
            "Check for Updates then offers versions still being tested, and the release once it is out.",
            width: SettingsForm.noteWidth)
        rows.append(form.grid.row(at: form.grid.numberOfRows - 1))
        // Below the note, as beside the checkbox it does not fit in every language.
        restoreRow = form.row(nil, restore)
        for row in rows + [restoreRow] { row?.isHidden = true }
    }

    /// Shows what holds as the tab opens.
    func show() {
        isAsked = isAsked || NSEvent.modifierFlags.contains(.option)
        update()
    }

    private func update() {
        receives.state = TestVersions.receives ? .on : .off
        let isShown = isAsked || TestVersions.receives
        for row in rows { row.isHidden = !isShown }
        restoreRow?.isHidden = !isShown || TestVersions.backups.all().isEmpty
        onResize()
    }

    private func change(to isOn: Bool) {
        guard isOn, let window else {
            TestVersions.receives = false
            return update()
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Receive test versions?")
        alert.informativeText = String(
            localized:
                "A test version can have faults. Treewise saves a copy of its settings first, which you can restore here. Your other devices that sync should run the same version."
        )
        alert.addButton(withTitle: String(localized: "Receive Test Versions"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn { self?.turnOn(on: window) }
            self?.update()
        }
    }

    private func turnOn(on window: NSWindow) {
        guard TestVersions.copySettings() else {
            let alert = NSAlert()
            alert.messageText = String(localized: "The settings could not be copied")
            alert.informativeText = String(
                localized: "Without a copy, Treewise does not turn on test versions.")
            // After the question's own sheet has gone.
            DispatchQueue.main.async { alert.beginSheetModal(for: window) { _ in } }
            return
        }
        TestVersions.receives = true
    }

    private func askToRestore() {
        let copies = TestVersions.backups.all()
        guard let window, !copies.isEmpty else { return }
        let choice = NSPopUpButton(frame: .zero, pullsDown: false)
        choice.addItems(withTitles: copies.map(Self.title(of:)))
        choice.sizeToFit()
        let alert = NSAlert()
        alert.messageText = String(localized: "Restore the settings of an earlier version?")
        alert.informativeText = String(
            localized:
                "Treewise quits and puts back this copy of its settings, patterns and templates. Sync goes off, so the newer ones do not come back from your cloud drives. Your files stay as they are."
        )
        alert.accessoryView = choice
        alert.addButton(withTitle: String(localized: "Restore and Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn,
                (try? TestVersions.backups.askToRestore(copies[choice.indexOfSelectedItem])) != nil
            else { return }
            NSApp.terminate(nil)
        }
    }

    private static func title(of copy: SettingsBackups.Backup) -> String {
        let date = copy.date.formatted(date: .abbreviated, time: .shortened)
        return copy.version.isEmpty
            ? date : String(localized: "Treewise \(copy.version), \(date)")
    }
}
