import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Names suggested by example of the selection (ADR 0175): the add-ons recognize in the
/// names of the files selected as examples, and the whole folder is judged against what
/// they find.
extension NameReviewModel {
    /// Whether this review recognizes in files selected as examples.
    public var isByExample: Bool { !examples.isEmpty }

    /// Asks `module`'s add-on which patterns the examples' names follow, and takes the
    /// best as the module's pattern, before the folder's own; nothing in a review
    /// without examples.
    func recognizeInExamples(_ module: inout NameReviewModule) async {
        guard isByExample else { return }
        module.examplesGiven = examples.count
        let templates = await templatesInExamples(for: module.description)
        module.exampleCandidates = candidates(
            templates, for: module.description, names: examples.map(\.name))
        take(examplesPattern: templates.first, for: &module)
    }

    /// Recognizes in the examples again with what their documents say (ADR 0168), and takes
    /// the best while the pattern is still a recognized one and nothing is applied.
    func recognizeInExamplesAgain(_ id: String) async {
        guard isByExample, outcome == nil,
            let description = modules.first(where: { $0.id == id })?.description
        else { return }
        let templates = await templatesInExamples(for: description)
        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        modules[index].exampleCandidates = candidates(
            templates, for: description, names: examples.map(\.name))
        let origin = modules[index].origin
        guard origin == .examples || Self.replaceableOrigins.contains(origin) else { return }
        take(examplesPattern: templates.first, for: &modules[index])
        replan()
    }

    /// Takes what `id` recognizes in the examples now as its pattern, whatever it has; false
    /// in a review without examples or when they give no pattern.
    func returnToExamplesPattern(_ id: String) async -> Bool {
        guard isByExample, let description = modules.first(where: { $0.id == id })?.description
        else { return false }
        let templates = await templatesInExamples(for: description)
        guard let index = modules.firstIndex(where: { $0.id == id }), !templates.isEmpty
        else { return false }
        modules[index].exampleCandidates = candidates(
            templates, for: description, names: examples.map(\.name))
        take(examplesPattern: templates.first, for: &modules[index])
        replan()
        return modules[index].origin == .examples
    }

    /// Makes the examples' pattern the folder's own for each add-on that still has it, once
    /// names were renamed with it, as a typed one is.
    func keepExamplesPatterns() async {
        guard outcome?.renamed.isEmpty == false else { return }
        let kept = modules.filter { $0.isOn && $0.origin == .examples }
        guard !kept.isEmpty else { return }
        for module in kept {
            settings.templates[module.id] = module.templateText
            settings.unlinkSavedPattern(for: module.id)
        }
        await saveSettings()
    }

    /// Where the pattern a module recognized comes from, for a pattern typed back to it.
    func originOfRecognized(_ module: NameReviewModule) -> NameReviewModule.Origin {
        module.origin == .examples ? .derived : module.origin
    }

    private func take(examplesPattern text: String?, for module: inout NameReviewModule) {
        guard let text, let template = Self.parse(text, for: module.description) else { return }
        module.templateText = text
        module.template = template
        module.templateProblem = nil
        module.origin = .examples
    }

    /// The patterns an add-on recognizes in the examples' names, with what the documents
    /// read so far gave for them; the same folder a year before is not asked.
    private func templatesInExamples(for description: AddOnDescription) async -> [String] {
        var found: [String: [String: NameTemplate.Value]] = [:]
        var scored: [String: [String: [ScoredValue]]] = [:]
        for file in examples {
            guard let findings = foundInContents[description.id]?[file.id] else { continue }
            if !findings.values.isEmpty { found[file.name] = findings.values }
            if !findings.candidates.isEmpty { scored[file.name] = findings.candidates }
        }
        let folder = NamesInFolder(
            names: examples.map(\.name), folderName: folder.name, years: nil, found: found,
            candidates: scored)
        return
            (try? await dependencies.host.derivedTemplates(
                moduleID: description.id, in: folder, licence: licence)) ?? []
    }
}
