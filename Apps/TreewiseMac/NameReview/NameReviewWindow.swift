import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleXPC
import TreewiseUI

/// Opens the overview of proposed names in a window of its own, so the folder stays
/// usable behind it (ADR 0057).
@MainActor
enum NameReviewWindow {
    private static let defaultSize = NSSize(width: 980, height: 620)
    private static let minimumSize = NSSize(width: 720, height: 420)
    /// The open windows, kept until they close.
    private static var open: [Open] = []

    private struct Open {
        let window: NSWindow
        let closer: NameReviewWindowCloser
    }

    /// Opens a review of the browser's selection, or of its folder's files.
    static func show(for browser: BrowserState, undoManager: UndoManager?) {
        Task {
            // The folder's settings may have changed on another device (ADR 0144).
            await SyncWatcher.refresh()
            guard
                let model = await browser.makeNameReview(
                    host: AppServices.moduleHost, store: AppServices.folderSettings)
            else { return }
            await open(model, browser: browser, undoManager: undoManager)
        }
    }

    /// Opens a review of the files of the browser's folder, whatever is selected.
    static func showWholeFolder(of browser: BrowserState, undoManager: UndoManager?) {
        Task {
            // The folder's settings may have changed on another device (ADR 0144).
            await SyncWatcher.refresh()
            guard
                let model = await browser.makeFolderNameReview(
                    host: AppServices.moduleHost, store: AppServices.folderSettings)
            else {
                return
            }
            await open(model, browser: browser, undoManager: undoManager)
        }
    }

    /// Opens a review of the files of the browser's folder, with the pattern recognized in
    /// the selected files (ADR 0175).
    static func showByExample(of browser: BrowserState, undoManager: UndoManager?) {
        Task {
            // The folder's settings may have changed on another device (ADR 0144).
            await SyncWatcher.refresh()
            guard
                let model = await browser.makeExampleNameReview(
                    host: AppServices.moduleHost, store: AppServices.folderSettings)
            else { return }
            await open(model, browser: browser, undoManager: undoManager)
        }
    }

    /// Shows the overview and starts its reading, after the notice that an add-on reads
    /// documents' text, when it is due: nothing is read before the answer (ADR 0161).
    private static func open(
        _ model: NameReviewModel, browser: BrowserState, undoManager: UndoManager?
    ) async {
        let window = present(model, browser: browser, undoManager: undoManager)
        RecognitionWarming.warmIfDue()
        await ContentsNoticeAlert.askIfDue(
            on: window, settings: browser.settings,
            licence: browser.licences?.context() ?? .none)
        await model.start()
    }

    private static func present(
        _ model: NameReviewModel, browser: BrowserState, undoManager: UndoManager?
    ) -> NSWindow {
        let window = NameReviewNSWindow(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: false)
        window.title = String(localized: "Suggest Names: \(model.folder.name)")
        window.minSize = minimumSize
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentViewController = NameReviewController(
            model: model, browser: browser, undoManager: undoManager,
            close: { [weak window] in window?.close() })
        // A window takes the size of the content it is given, here its smallest.
        window.setContentSize(defaultSize)
        window.center()
        let closing = NameReviewWindowCloser(model: model) { window in
            open.removeAll { $0.window === window }
        }
        window.delegate = closing
        open.append(.init(window: window, closer: closing))
        window.makeKeyAndOrderFront(nil)
        return window
    }
}

/// Stops a review's reading when its window closes. Its Quick Look preview closes itself
/// with the window (`QuickLookView`).
@MainActor
final class NameReviewWindowCloser: NSObject, NSWindowDelegate {
    private let model: NameReviewModel
    private let onClose: (NSWindow) -> Void

    init(model: NameReviewModel, onClose: @escaping (NSWindow) -> Void) {
        self.model = model
        self.onClose = onClose
    }

    func windowWillClose(_ notification: Notification) {
        model.stop()
        guard let window = notification.object as? NSWindow else { return }
        onClose(window)
    }
}
