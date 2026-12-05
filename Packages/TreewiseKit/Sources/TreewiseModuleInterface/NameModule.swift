import Foundation
import TreewiseCore

/// A module that finds what a file's name should say (ADR 0057). It receives data
/// and returns the values of its fields; Treewise makes the names from them with the
/// user's template. It gets no way to reach a file, and on the Mac it runs in a service
/// without access to the network or the user's files. Treewise asks it about several files
/// at the same time (ADR 0073), so it keeps no state between requests.
///
/// This interface is internal to Treewise: it has no stability promise, and the
/// official app loads no third-party modules (ADR 0055).
public protocol NameModule: AddOnModule {
    /// Returns ranked sets of values for an item, best first. An empty result means
    /// the module has nothing to suggest.
    func fieldValues(for request: NameRequest) async throws -> [[String: NameTemplate.Value]]
    /// The values of its fields a file's contents give, for a module that declares content
    /// (ADR 0059): asked before `fieldValues`, which gets them in `NameRequest.contentValues`.
    /// Empty when the contents give none.
    func contentValues(for request: ContentRequest) async throws -> [String: NameTemplate.Value]
    /// What a file's contents give, with every value found per field and its score
    /// (ADR 0169); `values` holds the best, as `contentValues` gives them.
    func contentFindings(for request: ContentRequest) async throws -> ContentFindings
    /// The template these names in a folder follow, or nil when the module recognizes none.
    func derivedTemplate(fromNames names: [String], folderName: String) -> String?
    /// The template, for a module whose licence decides whether it recognizes one; a paid
    /// module without a licence gives none (ADR 0071).
    func derivedTemplate(fromNames names: [String], folderName: String, licence: LicenceContext)
        -> String?
    /// The templates these names might follow, the best first, for the user to pick from
    /// (ADR 0067); a module that recognizes one template gives that one.
    func derivedTemplates(fromNames names: [String], folderName: String, licence: LicenceContext)
        -> [String]
    /// The templates, for a module that reads the same folder a year before (ADR 0090):
    /// `years` holds the folder's year and those names, or is nil without them.
    func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        licence: LicenceContext
    ) -> [String]
    /// The templates, for a module that reads contents (ADR 0168): `found` holds, by name,
    /// the values the contents of that name's file gave, for the names whose file was read.
    /// Values only, never contents (ADR 0059).
    func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        found: [String: [String: NameTemplate.Value]], licence: LicenceContext
    ) -> [String]
    /// The templates a folder's names follow, with everything `folder` holds: the year
    /// before, and what the contents gave with their candidates (ADR 0169).
    func derivedTemplates(in folder: NamesInFolder, licence: LicenceContext) -> [String]
}

extension NameModule {
    /// A module that reads no contents finds nothing in them.
    public func contentValues(for request: ContentRequest) async throws
        -> [String: NameTemplate.Value]
    {
        [:]
    }

    /// A module that gives no candidates finds its values only.
    public func contentFindings(for request: ContentRequest) async throws -> ContentFindings {
        ContentFindings(values: try await contentValues(for: request))
    }

    /// A module that reads no candidates recognizes with the values alone.
    public func derivedTemplates(in folder: NamesInFolder, licence: LicenceContext) -> [String] {
        derivedTemplates(
            fromNames: folder.names, folderName: folder.folderName, years: folder.years,
            found: folder.found, licence: licence)
    }

    /// A module starts from its default template unless it can recognize one.
    public func derivedTemplate(fromNames names: [String], folderName: String) -> String? {
        nil
    }

    /// A module that needs no licence recognizes whatever its licence.
    public func derivedTemplate(
        fromNames names: [String], folderName: String, licence: LicenceContext
    ) -> String? {
        derivedTemplate(fromNames: names, folderName: folderName)
    }

    /// The one template it recognizes, if any.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, licence: LicenceContext
    ) -> [String] {
        [derivedTemplate(fromNames: names, folderName: folderName, licence: licence)]
            .compactMap(\.self)
    }

    /// A module that does not read the year before recognizes from the folder's names.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        licence: LicenceContext
    ) -> [String] {
        derivedTemplates(fromNames: names, folderName: folderName, licence: licence)
    }

    /// A module that reads no contents recognizes from the names alone.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        found: [String: [String: NameTemplate.Value]], licence: LicenceContext
    ) -> [String] {
        derivedTemplates(fromNames: names, folderName: folderName, years: years, licence: licence)
    }
}
