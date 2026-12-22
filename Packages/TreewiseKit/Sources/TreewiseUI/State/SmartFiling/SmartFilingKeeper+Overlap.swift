import Foundation
import TreewiseCore
import TreewiseFileSystem

/// How a folder about to be pointed at lies to those Treewise learns from already.
public enum SmartFilingOverlap: Equatable, Sendable {
    /// It is inside this one, which reads it already.
    case inside(SmartFilingFolder)
    /// It holds these, which it would read a second time.
    case above([SmartFilingFolder])
}

/// A folder inside or above one learned from (ADR 0187): one inside is refused, one
/// above replaces those it holds, so no document counts twice.
extension SmartFilingKeeper {
    /// How `folder` lies to the folders learned from, or nil where it is none of them, or one
    /// of them, which is changed.
    public func overlap(of folder: FileItem.ID) -> SmartFilingOverlap? {
        let path = Self.components(folder.rawValue)
        let folders = learned.map(\.folder)
        if let outer = folders.first(where: { Self.isBelow(path, Self.components($0.path)) }) {
            return .inside(outer)
        }
        let inner = folders.filter { Self.isBelow(Self.components($0.path), path) }
        return inner.isEmpty ? nil : .above(inner)
    }

    /// Has Treewise learn from a folder in place of those inside it it learned from.
    public func learn(
        from folder: FileItem.ID, _ source: SmartFilingSource, replacing ids: [String]
    ) async {
        for id in ids { await forget(id) }
        await learn(from: folder, source)
    }

    /// The names in a path, from the top down.
    static func names(_ path: String) -> [String] {
        (path as NSString).standardizingPath.split(separator: "/").map(String.init)
    }

    /// The names in a path as the file system compares them.
    static func components(_ path: String) -> [String] {
        names(path).map { $0.precomposedStringWithCanonicalMapping.lowercased() }
    }

    /// Whether `path` is strictly below `folder`.
    static func isBelow(_ path: [String], _ folder: [String]) -> Bool {
        path.count > folder.count && Array(path.prefix(folder.count)) == folder
    }
}
