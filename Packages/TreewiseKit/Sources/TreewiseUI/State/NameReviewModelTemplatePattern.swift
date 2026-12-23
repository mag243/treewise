import TreewiseCore

/// The pattern a folder's template has for it.
public struct TemplatePattern: Hashable, Sendable {
    /// The template's name.
    public let templateName: String
    /// The pattern.
    public let text: String
}

/// Going back to the pattern of the folder's template (ADR 0198).
extension NameReviewModel {
    /// The folder's place in the template it came from, or nil when no template is known.
    func readPlaceInTemplate() async -> TemplateOfFolder.Place? {
        let templates = await dependencies.folderTemplates?.templates() ?? []
        guard !templates.isEmpty else { return nil }
        return await TemplateOfFolder.find(
            folder.id, among: templates, settings: dependencies.store
        ).template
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

    /// Gives the add-on the pattern of the folder's template; the folder keeps it as any
    /// change here, on renaming or when asked (ADR 0176).
    public func useTemplatePattern(for moduleID: String) async {
        guard let pattern = templatePattern(for: moduleID) else { return }
        await useFoundPattern(pattern.text, for: moduleID)
    }
}
