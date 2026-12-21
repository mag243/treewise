import Foundation
import TreewiseCore

/// Why a module gave no answer. None of this stops the app: it goes on with the
/// proposals it has (ADR 0057).
public enum NameModuleHostError: Error, Hashable, Sendable {
    /// The modules' process could not be reached, or stopped.
    case unavailable
    /// No answer came in time.
    case timedOut
    /// The module failed, or is not known.
    case moduleFailed
    /// The answer could not be read.
    case invalidResponse
    /// The answer was larger than an answer of its kind may be.
    case tooLarge
}

/// Where the app reaches its modules, wherever they run (ADR 0057).
public protocol AddOnHosting: Sendable {
    /// The modules on offer.
    func availableModules() async throws -> [AddOnDescription]
    /// Asks a module for ranked sets of values. A request must hold only what the
    /// module declared.
    func fieldValues(moduleID: String, request: NameRequest) async throws
        -> [[String: NameTemplate.Value]]
    /// Asks a module that reads contents what a file's contents give (ADR 0059), with every
    /// value it found per field and its score (ADR 0169).
    func contentFindings(moduleID: String, request: ContentRequest) async throws
        -> ContentFindings
    /// Asks a module which templates a folder's names might follow, the best first; none
    /// when it recognizes none (ADR 0067), with the year before and what the files' contents
    /// gave, for a module that reads them (ADR 0090, ADR 0168).
    func derivedTemplates(moduleID: String, in folder: NamesInFolder, licence: LicenceContext)
        async throws -> [String]
    /// Asks a module what its licence lets it do; nil when it needs no licence (ADR 0071).
    func licenceState(moduleID: String, licence: LicenceContext) async throws
        -> ModuleLicenceState?
    /// Asks an add-on for filing what a file's contents say; nil while its licence does not
    /// let it work (ADR 0189).
    func smartFilingRecord(moduleID: String, request: ContentRequest) async throws
        -> SmartFilingRecord?
    /// Asks an add-on for filing to learn from the documents of a folder.
    func smartFilingLearned(moduleID: String, lesson: SmartFilingLesson) async throws
        -> SmartFilingLearned?
    /// Asks an add-on for filing where a document belongs.
    func smartFilingAdvice(moduleID: String, question: SmartFilingQuestion) async throws
        -> SmartFilingAdvice?
}

extension AddOnHosting {
    /// Asks a module that reads contents for the best values a file's contents give.
    public func contentValues(moduleID: String, request: ContentRequest) async throws
        -> [String: NameTemplate.Value]
    {
        try await contentFindings(moduleID: moduleID, request: request).values
    }

    /// Asks a module which templates a folder's names might follow, without the year before.
    public func derivedTemplates(
        moduleID: String, names: [String], folderName: String, licence: LicenceContext
    ) async throws -> [String] {
        try await derivedTemplates(
            moduleID: moduleID, in: NamesInFolder(names: names, folderName: folderName),
            licence: licence)
    }

    /// Asks a module which templates a folder's names might follow, from the names alone.
    public func derivedTemplates(
        moduleID: String, names: [String], folderName: String, years: FolderYears?,
        licence: LicenceContext
    ) async throws -> [String] {
        try await derivedTemplates(
            moduleID: moduleID,
            in: NamesInFolder(names: names, folderName: folderName, years: years),
            licence: licence)
    }
}
