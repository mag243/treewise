import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// The add-on that made what Treewise keeps of a folder, and the version of its writing
/// (ADR 0189).
public struct SmartFilingAddOn: Hashable, Sendable, Codable {
    /// The add-on's id.
    public let id: String
    /// The version of what it writes.
    public let version: Int

    /// Creates it.
    public init(id: String, version: Int) {
        self.id = id
        self.version = version
    }
}

/// What Treewise keeps of one folder it learns from: which documents were read, and what the
/// add-on learned from them, which only the add-on can read (ADR 0189).
public struct SmartFilingKnowledge: Hashable, Sendable, Codable {
    /// Who wrote the memory.
    public let addOn: SmartFilingAddOn
    /// The documents read, by their numbers.
    public var files: [Int: SmartFilingFile] = [:]
    /// The numbers of those that say nothing, as a scan without text.
    public var silent: Set<Int> = []
    /// What the add-on learned; nil until the first lesson.
    public var memory: SmartFilingMemory?
    /// How learning went, after the last lesson.
    public var report: SmartFilingReport?
    /// Whether every document was read and the last lesson given; false while a first
    /// reading is under way, when nothing is proposed from it yet.
    public var isComplete = false
    /// Where the folder was, as a bookmark that finds it after it was moved or renamed while
    /// Treewise did not look (ADR 0189).
    public var bookmark: Data?
    /// The folders left out, by their file identifiers, so one renamed stays left out
    /// (ADR 0189); nil before they were looked at.
    public var leftOutFolders: SmartFilingLeftOutRenames.Known?
    /// The user's choice with a folder left out written by its new name, for the app to keep
    /// as the folder's; nil where nothing left out was renamed.
    public var followedSource: SmartFilingSource?

    /// Creates knowledge of a folder not read yet.
    public init(addOn: SmartFilingAddOn) {
        self.addOn = addOn
    }
}
