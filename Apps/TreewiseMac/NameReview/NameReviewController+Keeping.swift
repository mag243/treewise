import AppKit
import TreewiseCore
import TreewiseUI

/// Keeping the pattern with Rename or Save Folder Settings, after asking where else it is
/// saved (ADR 0176, ADR 0198).
extension NameReviewController {
    /// Rename, or Save Folder Settings while that is what the button does.
    func apply() {
        guard !isAsking, let window = view.window else { return }
        isAsking = true
        Task {
            await applyAsking(on: window)
            isAsking = false
        }
    }

    private func applyAsking(on window: NSWindow) async {
        let question = await model.patternQuestion()
        var savesElsewhere = false
        if let question {
            switch await PatternQuestionSheet.ask(question, on: window) {
            case .cancel: return
            case .onlyHere: break
            case .elsewhere: savesElsewhere = true
            }
        }
        if model.offersKeepingSettings {
            await model.keepSettings()
            if savesElsewhere, let question { await save(question) }
            close()
            return
        }
        await model.apply()
        guard let outcome = model.outcome else { return }
        // Before the renaming registers its Undo, so Undo Rename takes back the names.
        if savesElsewhere, !outcome.renamed.isEmpty, let question { await save(question) }
        renaming = await browser.finishNameReview(outcome, undoManager: fileUndo)
    }

    private func save(_ question: PatternQuestion) async {
        switch question {
        case .template(let model):
            await model.save(
                templates: FolderTemplatesService.templates, settings: AppServices.folderSettings,
                undoManager: fileUndo)
        case .years(let model):
            await model.save(settings: AppServices.folderSettings, undoManager: fileUndo)
        }
    }
}
