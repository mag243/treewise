import TreewiseCore
import TreewiseModuleInterface

/// A saved pattern as an add-on's menu offers it (ADR 0068).
public struct SavedPatternChoice: Identifiable, Hashable, Sendable {
    /// The pattern.
    public let pattern: SavedPattern
    /// Why this add-on cannot use it, such as a field it does not know, or nil.
    public let problem: NameTemplate.Problem?
    /// Whether it is the add-on's pattern in this folder now.
    public let isCurrent: Bool

    public var id: SavedPattern.ID { pattern.id }

    /// A saved pattern, the current one or not, that cannot be used for `problem`.
    public init(pattern: SavedPattern, problem: NameTemplate.Problem?, isCurrent: Bool) {
        self.pattern = pattern
        self.problem = problem
        self.isCurrent = isCurrent
    }
}

/// Picking a saved pattern for an add-on, and saving an add-on's pattern (ADR 0068).
extension NameReviewModel {
    /// The saved patterns, in the user's order, each with whether this add-on can use it.
    public func savedPatternChoices(for moduleID: String) -> [SavedPatternChoice] {
        guard let module = modules.first(where: { $0.id == moduleID }) else { return [] }
        let fields = module.description.names.fields + NameTemplate.Field.suppliedByTreewise
        return dependencies.savedPatterns().patterns.map { pattern in
            var problem: NameTemplate.Problem?
            if case .failure(let found) = NameTemplate.parse(pattern.text, fields: fields) {
                problem = found
            }
            return SavedPatternChoice(
                pattern: pattern, problem: problem, isCurrent: module.templateText == pattern.text)
        }
    }

    /// Gives this folder a saved pattern for an add-on, as typing it would.
    public func useSavedPattern(_ id: SavedPattern.ID, for moduleID: String) async {
        guard let pattern = dependencies.savedPatterns().patterns.first(where: { $0.id == id })
        else { return }
        await setTemplate(moduleID, to: pattern.text)
        guard modules.first(where: { $0.id == moduleID })?.templateProblem == nil else { return }
        settings.use(pattern, for: moduleID)
    }

    /// Takes a pattern found in the folder; the folder follows no saved pattern then.
    public func useFoundPattern(_ text: String, for moduleID: String) async {
        await setTemplate(moduleID, to: text)
        settings.unlinkSavedPattern(for: moduleID)
    }

    /// The saved pattern the add-on's pattern here was picked from, when it has been changed
    /// since, for Update "name" (ADR 0068); nil otherwise.
    public func savedPatternToUpdate(for moduleID: String) -> SavedPattern? {
        guard settings.savedPatternLinks[moduleID]?.isChanged == true,
            canSavePattern(of: moduleID)
        else { return nil }
        return linkedSavedPattern(of: moduleID)
    }

    /// Gives the saved pattern the add-on's pattern was picked from this folder's text, and
    /// the folder follows it again, as do the folders that use it unchanged.
    public func updateSavedPattern(for moduleID: String) async {
        guard let pattern = savedPatternToUpdate(for: moduleID),
            let text = modules.first(where: { $0.id == moduleID })?.templateText
        else { return }
        dependencies.changeSavedPattern(pattern.id, text)
        if let updated = linkedSavedPattern(of: moduleID) { settings.use(updated, for: moduleID) }
    }

    /// The newer version of the saved pattern the add-on uses here unchanged, to offer with
    /// Use It and Keep Mine (ADR 0068); nil when there is none to offer.
    public func newerSavedPattern(for moduleID: String) -> SavedPattern? {
        settings.newerVersion(for: moduleID, in: dependencies.savedPatterns().patterns)
    }

    /// Takes the newer version of the add-on's saved pattern in this folder.
    public func useNewerSavedPattern(for moduleID: String) async {
        guard let pattern = newerSavedPattern(for: moduleID) else { return }
        await useSavedPattern(pattern.id, for: moduleID)
    }

    /// Keeps the add-on's pattern here and does not offer this newer version again.
    public func keepPatternInsteadOfNewer(for moduleID: String) async {
        guard let pattern = newerSavedPattern(for: moduleID) else { return }
        settings.skip(version: pattern.version, for: moduleID)
    }

    /// The saved pattern a module's pattern here was picked from, if it still exists.
    func linkedSavedPattern(of moduleID: String) -> SavedPattern? {
        guard let link = settings.savedPatternLinks[moduleID] else { return nil }
        return dependencies.savedPatterns().patterns.first { $0.id == link.id }
    }

    /// Ends the links to saved patterns that are gone, or that their module cannot use;
    /// each keeps its copy of the text. A newer version with the folder's own text is taken
    /// without asking.
    func dropStaleSavedPatternLinks(_ descriptions: [AddOnDescription]) async {
        guard !settings.savedPatternLinks.isEmpty else { return }
        let before = settings
        settings.dropLinks(notIn: dependencies.savedPatterns().patterns) { moduleID, text in
            descriptions.first { $0.id == moduleID }.map { Self.parse(text, for: $0) != nil }
                ?? false
        }
        // Nothing is being tried yet as the review opens.
        if settings != before { await saveSettings() }
    }

    /// Whether an add-on's pattern here can be saved: not while the one typed cannot be used.
    public func canSavePattern(of moduleID: String) -> Bool {
        modules.contains { $0.id == moduleID && $0.templateProblem == nil }
    }

    /// Saves an add-on's pattern in this folder under a name, when `canSavePattern`; returns
    /// why not, or nil.
    public func savePattern(of moduleID: String, as name: String) -> SavedPatterns.Problem? {
        guard canSavePattern(of: moduleID), let module = modules.first(where: { $0.id == moduleID })
        else { return nil }
        return dependencies.savePattern(name, module.templateText)
    }
}
