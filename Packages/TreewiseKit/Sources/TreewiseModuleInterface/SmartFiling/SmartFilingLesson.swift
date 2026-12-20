/// What changed in one folder the user pointed at, for an add-on to learn from (ADR 0189).
/// Many documents go in several lessons, each with the memory the one before gave.
public struct SmartFilingLesson: Hashable, Sendable, Codable {
    /// What was learned from the folder before, nil for the first lesson.
    public let memory: SmartFilingMemory?
    /// The name of the folder pointed at.
    public let folderName: String
    /// The documents to add. One whose number is known takes the place of that one.
    public let added: [FiledDocument]
    /// The numbers of the documents to forget.
    public let removed: [Int]
    /// Whether no lesson follows at once: only then is it learned how sure guesses are, and
    /// the report made.
    public let isLast: Bool
    /// The keys and the trial's dates (ADR 0071).
    public let licence: LicenceContext

    /// Creates a lesson.
    public init(
        memory: SmartFilingMemory?, folderName: String, added: [FiledDocument], removed: [Int] = [],
        isLast: Bool = true, licence: LicenceContext
    ) {
        self.memory = memory
        self.folderName = folderName
        self.added = added
        self.removed = removed
        self.isLast = isLast
        self.licence = licence
    }
}
