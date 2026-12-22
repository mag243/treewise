import Foundation
import TreewiseCore

/// How much one host gives back, alike wherever the modules run.
public enum AddOnLimits {
    /// The most templates a module's recognition offers (ADR 0067).
    public static let maximumTemplates = 5
    /// The most places taken from an add-on for filing: the few a proposal shows and the
    /// others its menu offers.
    public static let maximumPlaces = 8
    /// The largest answer accepted to a lesson, which holds all an add-on for filing
    /// learned from a folder: some 400 bytes for a document, so room for 40,000 (ADR 0189).
    public static let maximumMemoryBytes = 16_000_000
}

/// Runs add-ons inside the app's own process, as the iPad does with the free modules, which
/// are Treewise's own open-source code (ADR 0129). They get the same data as in the Mac's
/// service, nothing to reach a file by, and their answers keep the same limits; the Mac runs
/// its modules in a service of their own instead (ADR 0057).
public struct InProcessModuleHost: AddOnHosting {
    private let modules: [any AddOnModule]

    /// Creates a host that runs `modules` and no other.
    public init(modules: [any AddOnModule]) {
        self.modules = modules
    }

    public func availableModules() async throws -> [AddOnDescription] {
        modules.map(\.description)
    }

    public func fieldValues(moduleID: String, request: NameRequest) async throws
        -> [[String: NameTemplate.Value]]
    {
        try await nameModule(moduleID).fieldValues(for: request)
    }

    public func contentFindings(moduleID: String, request: ContentRequest) async throws
        -> ContentFindings
    {
        try await nameModule(moduleID).contentFindings(for: request)
    }

    public func derivedTemplates(
        moduleID: String, in folder: NamesInFolder, licence: LicenceContext
    ) async throws -> [String] {
        let templates = try nameModule(moduleID).derivedTemplates(in: folder, licence: licence)
        return Array(templates.prefix(AddOnLimits.maximumTemplates))
    }

    public func licenceState(moduleID: String, licence: LicenceContext) async throws
        -> ModuleLicenceState?
    {
        guard let module = modules.first(where: { $0.id == moduleID }) else {
            throw NameModuleHostError.moduleFailed
        }
        return module.licenceState(licence: licence)
    }

    public func smartFilingRecord(moduleID: String, request: ContentRequest) async throws
        -> SmartFilingRecord?
    {
        try await smartFilingModule(moduleID).record(for: request)
    }

    public func smartFilingLearned(moduleID: String, lesson: SmartFilingLesson) async throws
        -> SmartFilingLearned?
    {
        let learned = try await smartFilingModule(moduleID).learn(lesson)
        guard (learned?.memory.data.count ?? 0) <= AddOnLimits.maximumMemoryBytes else {
            throw NameModuleHostError.tooLarge
        }
        return learned
    }

    public func smartFilingAdvice(moduleID: String, question: SmartFilingQuestion) async throws
        -> SmartFilingAdvice?
    {
        try await smartFilingModule(moduleID).advice(on: question)?.limited
    }

    private func smartFilingModule(_ id: String) throws -> any SmartFilingModule {
        guard let module = modules.first(where: { $0.id == id }) as? any SmartFilingModule else {
            throw NameModuleHostError.moduleFailed
        }
        return module
    }

    private func nameModule(_ id: String) throws -> any NameModule {
        guard let module = modules.first(where: { $0.id == id }) as? any NameModule else {
            throw NameModuleHostError.moduleFailed
        }
        return module
    }
}
