import Foundation
import TreewiseCore

/// A folder's names, as a module recognizes the pattern they follow (ADR 0067), with the
/// same folder a year before (ADR 0090) and what the contents of its files gave (ADR 0168).
/// Values only, never contents (ADR 0059).
public struct NamesInFolder: Hashable, Sendable, Codable {
    /// The names of the folder's files.
    public var names: [String]
    /// The folder's name.
    public var folderName: String
    /// The folder's year and the names a year before, for a module that reads them.
    public var years: FolderYears?
    /// By name, what the contents of that name's file gave, for the files that were read.
    public var found: [String: [String: NameTemplate.Value]]
    /// By name, per field, every value the contents of that name's file gave, the best
    /// first, with its score (ADR 0169).
    public var candidates: [String: [String: [ScoredValue]]]

    /// Creates the names of a folder.
    public init(
        names: [String], folderName: String, years: FolderYears? = nil,
        found: [String: [String: NameTemplate.Value]] = [:],
        candidates: [String: [String: [ScoredValue]]] = [:]
    ) {
        self.names = names
        self.folderName = folderName
        self.years = years
        self.found = found
        self.candidates = candidates
    }
}
