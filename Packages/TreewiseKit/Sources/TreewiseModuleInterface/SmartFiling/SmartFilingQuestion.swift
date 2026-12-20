import Foundation

/// A document Treewise asks the place of (ADR 0189).
public struct SmartFilingQuestion: Hashable, Sendable, Codable {
    /// What was learned from one folder the user pointed at.
    public struct Learned: Hashable, Sendable, Codable {
        /// Treewise's id for the folder, which the places below it carry.
        public let id: String
        /// The folder's name.
        public let folderName: String
        /// What was learned.
        public let memory: SmartFilingMemory

        /// Creates it.
        public init(id: String, folderName: String, memory: SmartFilingMemory) {
            self.id = id
            self.folderName = folderName
            self.memory = memory
        }
    }

    /// The document's name, without its extension.
    public let name: String
    /// What it says.
    public let record: SmartFilingRecord
    /// What was learned from each folder the user pointed at.
    public let learned: [Learned]
    /// When the file was made, for the month of a document that gives no date (ADR 0190).
    public let created: Date?
    /// The keys and the trial's dates (ADR 0071).
    public let licence: LicenceContext

    /// Creates a question.
    public init(
        name: String, record: SmartFilingRecord, learned: [Learned], created: Date? = nil,
        licence: LicenceContext
    ) {
        self.name = name
        self.record = record
        self.learned = learned
        self.created = created
        self.licence = licence
    }
}
