import AppKit
import TreewiseFileSystem
import TreewiseUI

/// Settings' Other Apps pane, what Treewise does with other programs: where a folder from
/// another app opens and whether Treewise shows files in Finder's place (ADR 0177), the
/// terminal to open (ADR 0052), and git status with Install… when git is missing
/// (ADR 0149). Changes apply at once.
@MainActor
final class SettingsOtherAppsPane: NSViewController {
    private let settings: BrowserSettings
    private let git: GitStatusModel
    private lazy var gitStatus = SettingsForm.checkbox("Show Git status") { [settings, git] in
        // The model first, so whatever the setting's change redraws reads the new state.
        git.isEnabled = $0
        settings.showsGitStatus = $0
    }
    private let gitNote = NSTextField(wrappingLabelWithString: "")
    /// The row of Install…, shown only while git is missing.
    private var installRow: NSGridRow?
    private let fileViewerRows: FileViewerSettingsRows
    private lazy var terminal = SettingsForm.popUp(
        TerminalOpener.installedApps.map(\.name), accessibilityLabel: "Terminal app"
    ) { [settings] in settings.terminalApp = TerminalOpener.installedApps[$0].id }

    init(settings: BrowserSettings, fileViewer: FileViewerModel, git: GitStatusModel) {
        self.settings = settings
        self.git = git
        fileViewerRows = FileViewerSettingsRows(model: fileViewer)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let form = SettingsForm()
        fileViewerRows.add(to: form)
        form.group()
        form.row("Terminal app:", terminal)
        form.group()
        addGitRows(to: form)
        view = form.pane(width: SettingsWindow.paneSize.width)
        Observing.follow(self) { $0.update() }
    }

    private func update() {
        fileViewerRows.update()
        let chosen = TerminalOpener.chosenApp(in: settings)
        terminal.selectItem(at: TerminalOpener.installedApps.firstIndex { $0.id == chosen } ?? 0)
        showGit()
        // Rows that show only at times change what the pane holds.
        SettingsList.fit(self)
    }

    private func addGitRows(to form: SettingsForm) {
        form.row("Git:", gitStatus)
        gitNote.textColor = .secondaryLabelColor
        gitNote.preferredMaxLayoutWidth = SettingsForm.noteWidth
        form.row(nil, gitNote)
        installRow = form.row(nil, SettingsForm.button("Install…") { GitTool.requestInstall() })
    }

    private func showGit() {
        gitStatus.state = settings.showsGitStatus && git.hasGit ? .on : .off
        gitStatus.isEnabled = git.hasGit
        installRow?.isHidden = git.hasGit
        gitNote.stringValue =
            git.hasGit
            ? String(
                localized:
                    "Badges, the Git column and the branch for folders in a git repository. Treewise only reads them and never changes a repository."
            )
            : String(
                localized:
                    "Git isn't installed on this Mac. It comes with Apple's Command Line Tools.")
    }
}
