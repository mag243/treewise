import AppKit
import OSLog
import TreewiseCore
import TreewiseFileSystem

/// Builds the menu bar, has AppKit restore the windows of the launch before
/// (ADR 0083) or opens a first one (ADR 0081), and runs the offer to move to
/// Applications right after that, before anyone starts working in a window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Whether AppKit keeps an app's windows when it quits; an app's own value
    /// goes before the system setting "Close windows when quitting an application".
    private static let quitAlwaysKeepsWindows = "NSQuitAlwaysKeepsWindows"
    /// The app that shows files for Show in Finder; an app's own value goes before the
    /// Mac's, which may name Treewise (ADR 0177).
    private static let fileViewer = "NSFileViewer"

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Every quit keeps the windows for the next launch, whatever the system says.
        UserDefaults.standard.set(true, forKey: Self.quitAlwaysKeepsWindows)
        // Treewise's own Show in Finder opens Finder, also while Treewise is the Mac's
        // file viewer.
        UserDefaults.standard.set(FileViewerCheck.finder, forKey: Self.fileViewer)
        MainActor.assumeIsolated {
            MainMenu.install()
            // Before AppKit restores windows, so a restored one is kept on the main display too.
            MainDisplayKeeper.startIfTestRun()
        }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            if let appearance = LaunchOptions.appearance { NSApp.appearance = appearance }
            // AppKit restored the windows it kept between will- and did-finish-launching.
            AppServices.windows.openWindowIfNoneRestored()
            ApplicationsMover.offerIfNeeded()
            FileViewerQuestion.askIfNeeded()
            FolderSettingsCleaner.start(with: AppServices.folderSettings)
            FileOperationRunner.removeLeftoverArchiveCopies(in: LaunchOptions.locations)
            SyncWatcher.start()
            CommandChecks.start()
            RecognitionWarming.start()
            SmartFilingService.shared.start()
        }
    }

    /// Another app asks to show files or folders: Show in Finder while Treewise is the
    /// Mac's file viewer, a folder dropped on the Dock icon, `open -a` (ADR 0177). At a
    /// launch this comes before `applicationDidFinishLaunching`, so no window opens at the
    /// start folder beside it.
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { OutsideOpener.open(urls) }
    }

    /// Files named when Treewise is started from a command line, which AppKit hands over
    /// here instead of as URLs; shown the same way.
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        MainActor.assumeIsolated { OutsideOpener.open(filenames.map { URL(fileURLWithPath: $0) }) }
        sender.reply(toOpenOrPrint: .success)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in await SyncWatcher.refresh() }
        MainActor.assumeIsolated {
            Self.findGitInstalledSince()
            CommandChecks.checkAgain()
        }
    }

    /// Uses git once it is there, as after Install… in Settings, without a restart
    /// (ADR 0149).
    @MainActor
    private static func findGitInstalledSince() {
        guard !AppServices.gitStatus.hasGit, let tool = GitTool.find() else { return }
        AppServices.gitStatus.use(GitStatusReader(tool: tool))
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            ArchiveEntryDrag.releasePromises()
            FileOperationRunner.removeLeftoverArchiveCopies(in: LaunchOptions.locations)
        }
        return .terminateNow
    }

    /// The last thing Treewise does: a copy of the settings put back, when asked for, once
    /// nothing keeps settings any more (ADR 0201).
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { TestVersions.restoreIfAsked() }
    }

    /// Treewise keeps running without windows, as Finder does.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// A click on the Dock icon with no window open opens one.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { MainActor.assumeIsolated { AppServices.windows.openWindow() } }
        return true
    }

    /// File > New Window (⌘N): a window at the start folder (ADR 0023).
    @MainActor @objc func newWindow(_ sender: Any?) {
        AppServices.windows.openWindow()
    }

    /// File > New Tab when no browser window is open, which opens one: AppKit
    /// asks the responder chain, which ends here. A browser window answers it
    /// itself, also while it shows a sheet, when it takes no tab.
    @MainActor @objc func newWindowForTab(_ sender: Any?) {
        guard NSApp.mainWindow.flatMap(AppServices.windows.browser(of:)) == nil else { return }
        Logger(subsystem: LogSubsystem.name, category: "tabs").info("New tab")
        AppServices.windows.openWindow()
    }

    /// Treewise > Settings… (⌘,).
    @MainActor @objc func showSettings(_ sender: Any?) {
        SettingsWindow.show()
    }
}
