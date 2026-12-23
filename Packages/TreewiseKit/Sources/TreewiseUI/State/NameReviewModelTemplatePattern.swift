import Foundation
import TreewiseCore

/// The pattern a folder's template has for it.
public struct TemplatePattern: Hashable, Sendable {
    /// The template's name.
    public let templateName: String
    /// The pattern.
    public let text: String
}

/// What is asked before a changed pattern is kept (ADR 0198).
public enum PatternQuestion {
    /// Save to Template or Only This Folder.
    case template(SaveToTemplateModel)
    /// The same folder in the other years, for a folder that came from no template.
    case years(PatternElsewhereModel)
}

/// Following the pattern of the folder's template, and saving one to it (ADR 0198).
extension NameReviewModel {
    /// The settings that keeping would make the folder's own: a pattern recognized in the
    /// examples or in the folder counts as a typed one (ADR 0175, ADR 0195).
    var settingsToKeep: FolderSettings {
        var kept = settings
        for module in modules where module.isOn {
            switch module.origin {
            case .examples:
                kept.templates[module.id] = module.templateText
                kept.unlinkSavedPattern(for: module.id)
            case .derived where module.template != nil:
                kept.templates[module.id] = module.templateText
            default: break
            }
        }
        return kept
    }

    /// What to ask before the pattern is kept: nil when keeping changes no pattern, the
    /// folder goes back to its template's, or there is nowhere else to save it.
    public func patternQuestion() async -> PatternQuestion? {
        let kept = settingsToKeep
        guard let pattern = kept.keptPattern, pattern != keptSettings.keptPattern,
            let names = FolderNameSettings(kept)
        else { return nil }
        let templates = await dependencies.folderTemplates?.templates() ?? []
        if let place = inTemplate {
            guard place.names?.pattern != pattern else { return nil }
            return .template(await saveToTemplate(names, at: place, among: templates))
        }
        return await PatternElsewhereModel.make(
            for: folder, names: names, in: dependencies.operations, templates: templates,
            settings: dependencies.store
        ).map(PatternQuestion.years)
    }

    private func saveToTemplate(
        _ names: FolderNameSettings, at place: FollowedTemplate, among templates: [FolderTemplate]
    ) async -> SaveToTemplateModel {
        let operations = dependencies.operations
        let found = await dependencies.store.folders(
            madeFrom: place.template.id, at: place.path, following: templates,
            isThere: { await (try? operations.item(at: $0)) != nil })
        return SaveToTemplateModel(folder: folder, names: names, at: place, among: found)
    }

    /// The name of the template an add-on's pattern here comes from; nil when the pattern is
    /// the folder's own.
    public func followedTemplateName(for moduleID: String) -> String? {
        guard let place = inTemplate, let text = place.names?.pattern,
            let module = modules.first(where: { $0.id == moduleID }), module.isOn,
            module.origin == .kept, module.templateText == text
        else { return nil }
        return place.template.name
    }

    /// The pattern of the folder's template for Use Template's Pattern in an add-on's menu;
    /// nil when there is none, the add-on has it already or cannot use it.
    public func templatePattern(for moduleID: String) -> TemplatePattern? {
        guard let place = inTemplate, let text = place.names?.pattern,
            let module = modules.first(where: { $0.id == moduleID }), module.isOn,
            text != module.templateText, Self.parse(text, for: module.description) != nil
        else { return nil }
        return TemplatePattern(templateName: place.template.name, text: text)
    }

    /// Gives the add-on the pattern of the folder's template; the folder follows it again
    /// once that is kept, on renaming or when asked (ADR 0176).
    public func useTemplatePattern(for moduleID: String) async {
        guard let pattern = templatePattern(for: moduleID) else { return }
        await useFoundPattern(pattern.text, for: moduleID)
    }

    /// The template Save to Template in an add-on's menu saves its pattern to; nil when the
    /// folder came from none, or the pattern is the template's or cannot be used.
    public func templateToSaveTo(for moduleID: String) -> String? {
        guard let place = inTemplate,
            let module = modules.first(where: { $0.id == moduleID }), module.isOn,
            module.templateProblem == nil, module.template != nil,
            module.templateText != place.names?.pattern
        else { return nil }
        return place.template.name
    }

    /// Save to Template: the add-on's pattern becomes the template's at once, as Update
    /// "name" changes a saved pattern, and the folder follows it.
    public func savePatternToTemplate(
        for moduleID: String, templates: FolderTemplatesModel, undoManager: UndoManager?
    ) async {
        guard templateToSaveTo(for: moduleID) != nil, let place = inTemplate,
            let text = modules.first(where: { $0.id == moduleID })?.templateText,
            let names = FolderNameSettings(settingsToKeep)
        else { return }
        var saved = names
        // The add-on asked, also where another before it has a pattern.
        saved.patterns = [moduleID: text]
        let model = await saveToTemplate(saved, at: place, among: templates.templates)
        await model.save(
            templates: templates, settings: dependencies.store, undoManager: undoManager)
        inTemplate = templates.templates.first { $0.id == place.template.id }.map {
            FollowedTemplate(template: $0, path: place.path)
        }
        settings.templates[moduleID] = text
        settings.unlinkSavedPattern(for: moduleID)
        keptSettings.templates = settings.templates
        keptSettings.savedPatternLinks = settings.savedPatternLinks
        if let index = modules.firstIndex(where: { $0.id == moduleID }) {
            modules[index].origin = .kept
        }
    }
}
