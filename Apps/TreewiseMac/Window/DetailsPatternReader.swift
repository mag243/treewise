import AppKit
import TreewiseCore
import TreewiseUI

/// Reads the name pattern of the folder the details pane shows, and reads it again when
/// folders' settings or the add-ons change (ADR 0195).
@MainActor
final class DetailsPatternReader {
    /// What the pattern was read by; another one makes it be read again.
    private struct Key: Equatable {
        let folder: FileItem.ID
        let revision: Int
        let addOns: AddOnPreferences
    }

    /// The folder's pattern, or why it has none; nil until it is read, and without an add-on
    /// for names.
    private(set) var pattern: FolderPattern?
    /// Called when a pattern was read.
    var changed: () -> Void = {}

    private let browser: BrowserState
    private var key: Key?
    private var reading: Task<Void, Never>?

    init(browser: BrowserState) { self.browser = browser }

    /// Has the reader follow `folder`, or nothing; true when the pattern read of another
    /// folder went.
    func follow(_ folder: FileItem.ID?) -> Bool {
        let now = folder.map {
            Key(
                folder: $0, revision: AppServices.folderPatterns.revision,
                addOns: browser.settings.addOns)
        }
        guard now != key else { return false }
        let isAnotherFolder = now?.folder != key?.folder
        key = now
        reading?.cancel()
        // The pattern of the same folder stays until it is read again, so it does not blink.
        let went = isAnotherFolder && pattern != nil
        if isAnotherFolder { pattern = nil }
        if let now { read(now) }
        return went
    }

    private func read(_ key: Key) {
        reading = Task { [weak self, browser] in
            let found = await browser.pattern(
                ofFolder: key.folder, host: AppServices.moduleHost,
                store: AppServices.folderSettings)
            guard let self, !Task.isCancelled, self.key == key, found != pattern else { return }
            pattern = found
            changed()
        }
    }
}
