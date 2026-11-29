import AppKit
import TreewiseCore
import TreewiseUI

/// The open history windows, one for each item (ADR 0153): Show History… on an item whose
/// window is open brings that window forward.
@MainActor
enum HistoryWindows {
    private static var open: [FileHistorySubject: HistoryWindowController] = [:]

    /// Shows the history of `subject`, with `commit` chosen once read when given.
    static func show(_ subject: FileHistorySubject, choosing commit: GitCommit.ID? = nil) {
        if let controller = open[subject] {
            if commit != nil { controller.choose(commit) }
            controller.showWindow(nil)
            return
        }
        let model = FileHistoryModel(
            subject: subject, reader: AppServices.gitHistory, watcher: AppServices.gitWatcher)
        let controller = HistoryWindowController(model: model, choosing: commit) {
            open[subject] = nil
        }
        open[subject] = controller
        controller.showWindow(nil)
    }
}
