import AppKit
import TreewiseCore
import TreewiseUI

/// Connects the Patterns menu to an add-on's pattern in the overview.
@MainActor
struct PatternsMenuMaker {
    let model: NameReviewModel
    let moduleID: String

    /// The menu; `save` asks the name to save the pattern under.
    func menu(save: @escaping (String) -> Void) -> SavedPatternsMenu {
        let (model, id) = (model, moduleID)
        let now: @MainActor () -> NameReviewModule? = { model.modules.first { $0.id == id } }
        let menu = SavedPatternsMenu()
        menu.choices = { model.savedPatternChoices(for: id) }
        menu.found = { (now()?.candidates ?? [], now()?.templateText ?? "") }
        menu.examples = { now()?.exampleCandidates ?? [] }
        menu.use = { pattern in Task { await model.useSavedPattern(pattern, for: id) } }
        menu.useFound = { text in Task { await model.useFoundPattern(text, for: id) } }
        menu.recognizes = { now()?.description.takesTheDefaultModulesPart ?? true }
        menu.reset = { Task { await model.resetTemplate(id) } }
        connectTemplate(of: menu)
        menu.toUpdate = { model.savedPatternToUpdate(for: id)?.name }
        menu.update = { Task { await model.updateSavedPattern(for: id) } }
        menu.save = { save(id) }
        menu.canSave = { model.canSavePattern(of: id) }
        menu.edit = { SettingsWindow.show() }
        return menu
    }

    /// Going back to the pattern of the folder's template and saving one to it (ADR 0198).
    private func connectTemplate(of menu: SavedPatternsMenu) {
        let (model, id) = (model, moduleID)
        menu.template = { (model.templatePattern(for: id), model.templateToSaveTo(for: id)) }
        menu.useTemplate = { Task { await model.useTemplatePattern(for: id) } }
        menu.saveToTemplate = {
            Task {
                await model.savePatternToTemplate(
                    for: id, templates: FolderTemplatesService.templates,
                    undoManager: SharedUndo.manager)
            }
        }
    }
}
