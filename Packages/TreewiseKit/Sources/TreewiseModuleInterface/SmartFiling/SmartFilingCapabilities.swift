/// What an add-on that finds where files belong needs, beside what every add-on has
/// (ADR 0189).
public struct SmartFilingCapabilities: Hashable, Sendable, Codable {
    /// The types of the files it reads by itself, as uniform type identifiers.
    public let contentTypes: Set<String>
    /// The content its requests must hold.
    public let neededContent: Set<ModuleContentKind>
    /// How many first pages of a PDF it reads, at most 3 (ADR 0061).
    public let contentPages: Int
    /// The version of the records and memories it makes: what another version made it cannot
    /// read, so Treewise reads those folders again.
    public let version: Int

    /// Creates what an add-on for filing needs.
    public init(
        contentTypes: Set<String>, neededContent: Set<ModuleContentKind>, contentPages: Int,
        version: Int
    ) {
        self.contentTypes = contentTypes
        self.neededContent = neededContent
        self.contentPages = contentPages
        self.version = version
    }
}
