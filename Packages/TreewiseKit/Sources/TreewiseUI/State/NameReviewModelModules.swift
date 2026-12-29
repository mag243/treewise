import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

extension NameReviewModel {
    /// Turns a module on or off, for this folder. The last one that may work stays on, and
    /// one that may not work, as without a licence, cannot be turned on (ADR 0071).
    public func setModule(_ id: String, on: Bool) async {
        guard working.contains(id), on || enabled != [id] else { return }
        settings.setModule(id, on: on, order: modules.map(\.id))
        for index in modules.indices {
            modules[index].isOn = enabled.contains(modules[index].id)
        }
        session?.setModuleOrder(enabled)
        replan()
        if on { recognizeWithContents() }
    }

    /// Moves a module to a place in the folder's order (ADR 0065). A row that waits for an
    /// approval shows the first option of the new order.
    public func moveModule(_ id: String, to index: Int) async {
        let catalog = modules.map(\.id)
        settings.moveModule(id, to: index, catalog: catalog)
        let order = settings.ordered(catalog)
        modules.sort { (order.firstIndex(of: $0.id) ?? 0) < (order.firstIndex(of: $1.id) ?? 0) }
        session?.reorderModules(enabled)
        refreshConflicts()
    }

    /// Takes what was typed as a module's template. One that cannot be used shows why,
    /// and the last usable one stays in force. Names follow without asking the module.
    /// Spaces at its ends are dropped. Nothing is stored until the pattern is kept
    /// (ADR 0176).
    public func setTemplate(_ id: String, to written: String) async {
        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        // A space at either end belongs to no name, so the pattern does not keep it.
        let text = written.trimmingCharacters(in: .whitespaces)
        modules[index].lastUsableText = modules[index].textInForce
        modules[index].templateText = text
        let parsed = NameTemplate.parse(
            text,
            fields: modules[index].description.names.fields + NameTemplate.Field.suppliedByTreewise)
        switch parsed {
        case .failure(let problem):
            modules[index].templateProblem = problem
        case .success(let template):
            modules[index].templateProblem = nil
            modules[index].template = template
            modules[index].origin = originOfTyped(text, in: modules[index])
            settings.changeTemplate(text, for: id, savedText: linkedSavedPattern(of: id)?.text)
            replan()
        }
    }

    /// Where a typed pattern comes from: typed back to the folder's own or to the recognized
    /// one, it is that one again.
    private func originOfTyped(_ text: String, in module: NameReviewModule)
        -> NameReviewModule.Origin
    {
        if text == keptSettings.templates[module.id] { return .kept }
        return text == module.recognized ? originOfRecognized(module) : .user
    }

    /// Returns to what the module recognizes in this folder, or to its default; in a review
    /// by example, to what it recognizes in the examples, and the folder keeps its own
    /// (ADR 0175).
    public func resetTemplate(_ id: String) async {
        guard modules.contains(where: { $0.id == id }) else { return }
        if await returnToExamplesPattern(id) { return }
        settings.templates[id] = nil
        settings.unlinkSavedPattern(for: id)
        // Recognized anew, with what the documents read so far say (ADR 0168).
        await recognizeAgain(id)
        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        applyRecognized(to: &modules[index])
        replan()
    }

    /// Uses the user's own default pattern in this folder, which then keeps it.
    public func useDefaultPattern(_ id: String) async {
        await setTemplate(id, to: dependencies.defaultPattern)
    }

    /// The user's own default pattern.
    public var defaultPattern: String { dependencies.defaultPattern }

    /// Whether a whole-folder review always leaves this file out.
    public func alwaysSkip(_ id: FileItem.ID) async {
        guard let item = items.first(where: { $0.id == id }) else { return }
        settings.alwaysSkipped.insert(item.name)
        replan()
    }

    /// Takes a file back into the list.
    public func stopAlwaysSkipping(_ id: FileItem.ID) async {
        guard let item = items.first(where: { $0.id == id }) else { return }
        settings.alwaysSkipped.remove(item.name)
        replan()
    }

    /// Decides again what happens to every item, from what is known now, and asks for
    /// what is still missing.
    func replan() {
        let on = modules.filter(\.isOn)
        let reviewModules = on.compactMap { module in
            namingTemplate(of: module).map { NameReviewRules.Module(id: module.id, template: $0) }
        }
        var pending: [(item: FileItem, module: NameReviewModule)] = []
        let spellings = senderSpellings()
        let forms = senderForms(templates: reviewModules.map(\.template))
        for item in items {
            guard let contentType = facts[item.id]?.contentType else { continue }
            let handledBy = on.filter {
                ModuleScope.handles(
                    contentTypes: $0.description.names.contentTypes, contentType: contentType)
            }.map(\.id)
            let plan = NameReviewRules.plan(
                for: .init(name: item.name, kind: item.kind, handledBy: handledBy),
                in: .init(
                    name: folder.name, alwaysSkipped: settings.alwaysSkipped,
                    foldersAbove: foldersAbove, declinedRepairs: settings.declinedRepairs,
                    senderSpellings: spellings, senderForms: forms),
                scope: scope, modules: reviewModules,
                found: foundInContents.compactMapValues { $0[item.id]?.values })
            plans[item.id] = plan
            // A row that repairs a fitting name offers the repair, as one that repairs
            // spaces does, not the name as it is (ADR 0169, ADR 0171).
            let fitting = plan?.repair != nil ? [] : plan?.fittingModules ?? []
            session?.setFit(item.id, moduleIDs: fitting)
            // A module without a pattern here still handles the file, so it is not out of scope.
            session?.setOutOfScope(item.id, handledBy.isEmpty)
            session?.replaceProposals(
                plan?.repair.map { [$0] } ?? [], from: NameProposal.treewiseID, for: item.id)
            for module in modules { refreshProposals(of: item, from: module.id) }
            for id in plan?.modulesToAsk ?? [] where answers[item.id]?[id] == nil {
                if let module = on.first(where: { $0.id == id }) { pending.append((item, module)) }
            }
        }
        refreshConflicts()
        ask(pending)
    }

    /// Makes an item's proposals from a module's answer and its template; `given` are the
    /// names of the files before it in the list, which a series counts on from (ADR 0064).
    func refreshProposals(of item: FileItem, from moduleID: String, after given: [String]? = nil) {
        let given = given ?? givenBefore[item.id] ?? []
        guard let module = modules.first(where: { $0.id == moduleID }), module.isOn,
            let template = namingTemplate(of: module),
            plans[item.id]?.modulesToAsk.contains(moduleID) == true,
            let values = answers[item.id]?[moduleID]
        else {
            session?.replaceProposals([], from: moduleID, for: item.id)
            return
        }
        let spellings = senderSpellings()
        // A new name writes its sender as the folder's repairs do (ADR 0171).
        let spelled = values.map { set in
            guard case .text(let sender) = set["sender"],
                let right = spellings.rightSpelling(of: sender)
            else { return set }
            return set.merging(["sender": .text(right)]) { _, new in new }
        }
        let proposals = NameProposal.make(
            from: spelled, template: template, moduleID: moduleID, folderName: folder.name,
            foldersAbove: foldersAbove, suggestedDate: facts[item.id]?.suggestedDate,
            folderNames: seriesNames(for: template).adding(given),
            namesYearBefore: FolderNames(yearBefore?.years.namesYearBefore ?? []),
            currentName: item.name)
        session?.replaceProposals(proposals, from: moduleID, for: item.id)
    }

    /// Finds what stands in the way of every name shown now, before anything is applied,
    /// once a series counts on through the list. Of files that want one name the first has
    /// it, and the later ones say so (ADR 0064).
    func refreshConflicts() {
        numberSeriesOn()
        let renames = (session?.entries ?? []).compactMap { entry -> BatchRename? in
            guard entry.state != .skipped, let name = entry.currentName, entry.problem == nil
            else { return nil }
            return BatchRename(
                item: entry.id, folder: entry.folder, from: entry.originalName,
                to: ProposedName.diskName(fromShown: name))
        }
        let plan = BatchRenamePlanner.plan(
            renames, namesInFolders: [folder.id: folderItems.map(\.name)])
        guard case .conflicts(let found) = plan else {
            conflicts = [:]
            return
        }
        conflicts = Dictionary(found.map { ($0.item, $0.kind) }) { first, _ in first }
        for rename in firstOfEachName(renames) {
            conflicts[rename.item] =
                isTaken(rename.to, besides: renames) ? .nameTaken(rename.to) : nil
        }
    }

    /// Stores the review's settings as the folder's, keeping what the stored ones say of
    /// templates as they are now, since those change outside the review (ADR 0097,
    /// ADR 0102). Only keeping does, and the links dropped at opening (ADR 0176).
    func saveSettings() async {
        var toSave = settings
        if let stored = await dependencies.store.settings(forFolderAt: folder.id.rawValue) {
            toSave.keepTemplates(of: stored)
        }
        // The template's pattern is not copied, so a change of it reaches the folder (ADR
        // 0198).
        if let names = inTemplate?.names, toSave.follows(names) { toSave.leave(to: names) }
        await dependencies.store.save(toSave, forFolderAt: folder.id.rawValue)
    }

    /// Whether the Rename button keeps the folder's settings instead: nothing is approved,
    /// and the review changed them, or an add-on's pattern comes from the examples
    /// (ADR 0176) or is recognized in the folder and not kept yet (ADR 0195). Not while a
    /// pattern typed cannot be used: what would be kept is not what shows.
    public var offersKeepingSettings: Bool {
        guard outcome == nil, session?.approvedRenames.isEmpty != false else { return false }
        guard !modules.contains(where: { $0.isOn && $0.templateProblem != nil }) else {
            return false
        }
        return settings != keptSettings || modules.contains(where: hasAPatternToKeep)
    }

    /// Whether the module found a pattern the folder's settings do not hold. The documents
    /// being read may still change it (ADR 0168).
    private func hasAPatternToKeep(_ module: NameReviewModule) -> Bool {
        guard module.isOn else { return false }
        return switch module.origin {
        case .examples: !examplesAreUnread
        case .derived: readingCount == 0 && settings.templates[module.id] == nil
        default: false
        }
    }

    /// Makes the settings as the review shows them the folder's own; a pattern recognized
    /// in the examples is kept as a typed one (ADR 0175), and so is one recognized in the
    /// folder, which is then not recognized again unless the user asks (ADR 0195).
    public func keepSettings() async {
        settings = settingsToKeep
        for index in modules.indices where modules[index].isOn {
            switch modules[index].origin {
            case .examples:
                modules[index].origin = .kept
            case .derived where modules[index].template != nil:
                modules[index].origin = .kept
            case .user: modules[index].origin = .kept
            default: break
            }
        }
        await saveSettings()
        keptSettings = settings
    }

    /// The module of `description` for this folder, its pattern recognized in `names`, the
    /// folder's names that are not of the files being named, `leftOut` of them.
    func makeModule(_ description: AddOnDescription, names: [String], leftOut: Int) async
        -> NameReviewModule
    {
        let years = years(for: description)
        let templates =
            (try? await dependencies.host.derivedTemplates(
                moduleID: description.id, names: names, folderName: folder.name, years: years,
                licence: licence)) ?? []
        let derived = templates.first
        // The default module imposes no pattern on a folder that shows none.
        let isDefault = description.takesTheDefaultModulesPart
        var module = NameReviewModule(
            description: description, isOn: enabled.contains(description.id),
            templateText: "", origin: .notRecognized,
            recognized: derived ?? (isDefault ? nil : description.names.defaultTemplate))
        module.licence = licenceStates[description.id]
        module.namesGiven = names.count + (years?.namesYearBefore.count ?? 0)
        module.namesLeftOut = leftOut
        module.candidates = candidates(templates, for: description, names: names)
        if years != nil, names.count < PatternFit.minimumFits, let before = yearBefore,
            !before.years.namesYearBefore.isEmpty
        {
            module.candidates = candidates(
                templates, for: description, names: before.years.namesYearBefore,
                fixed: before.folderValues)
            module.recognizedInYearBefore = derived != nil
        }
        if let own = settings.templates[description.id] {
            module.templateText = own
            module.origin = .kept
            module.template = Self.parse(own, for: description)
        }
        if module.template == nil { applyRecognized(to: &module) }
        await recognizeInExamples(&module)
        return module
    }

    /// Gives a module what it recognized, its default, or for selected files in a folder
    /// without a pattern, the user's own default.
    func applyRecognized(to module: inout NameReviewModule) {
        module.templateProblem = nil
        if let recognized = module.recognized {
            module.templateText = recognized
            module.template = Self.parse(recognized, for: module.description)
            module.origin =
                recognized == module.description.names.defaultTemplate ? .moduleDefault : .derived
        } else if scope == .selection {
            module.templateText = dependencies.defaultPattern
            module.template = Self.parse(dependencies.defaultPattern, for: module.description)
            module.origin = .usersDefault
        } else {
            module.templateText = ""
            module.template = nil
            module.origin = .notRecognized
        }
    }

    static func parse(_ text: String, for description: AddOnDescription) -> NameTemplate? {
        try? NameTemplate.parse(
            text, fields: description.names.fields + NameTemplate.Field.suppliedByTreewise
        ).get()
    }
}
