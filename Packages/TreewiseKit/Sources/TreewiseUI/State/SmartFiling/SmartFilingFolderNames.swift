import Foundation
import TreewiseCore

/// The names of the folders below one learned from, as a list shows them: each by its own
/// name, without the years and months it stands for, and with the folder above it only where
/// two have the same name.
public struct SmartFilingFolderNames {
    /// One folder's name.
    public struct Name: Hashable, Sendable {
        /// Its own name.
        public let own: String
        /// The folder above, where another folder in the list has the same name.
        public let above: String?
        /// The whole way to it, for the tooltip.
        public let way: String
    }

    private let root: String
    /// The folders of each name, whatever its case.
    private let same: [String: Set<[String]>]

    /// The names of `folders`, each the names from the folder at `root` down.
    public init(of folders: [[String]], below root: String) {
        self.root = root
        same = Dictionary(grouping: folders) { Self.own($0, below: root).lowercased() }
            .mapValues(Set.init)
    }

    /// The name of one of the folders, or of another below the same one.
    public func name(of folder: [String]) -> Name {
        let own = Self.own(folder, below: root)
        let isShared = (same[own.lowercased()] ?? []).subtracting([folder]).isEmpty == false
        return Name(
            own: own, above: isShared ? above(folder) : nil,
            way: SmartFilingReportText.name(folder, below: root))
    }

    private static func own(_ folder: [String], below root: String) -> String {
        folder.reversed().lazy.map(withoutPeriods).first { !$0.isEmpty }
            ?? (root as NSString).lastPathComponent
    }

    /// The nearest folder above the one that gives the name, or the period where nothing but
    /// a year or month tells the folder from the one learned from.
    private func above(_ folder: [String]) -> String? {
        let named = folder.map(Self.withoutPeriods).filter { !$0.isEmpty }
        return named.isEmpty
            ? folder.last.map(SmartFilingPeriods.shown) : named.dropLast().last
    }

    /// A folder's name without `{year}` and `{month}` and what joined them to the rest.
    private static func withoutPeriods(_ name: String) -> String {
        let shown = SmartFilingPeriods.shown(name)
        let rest = shown.replacing(/\{(year|month)\}/, with: "")
        guard rest != shown else { return shown }
        return rest.trimmingCharacters(in: CharacterSet(charactersIn: " -_.,()"))
    }
}
