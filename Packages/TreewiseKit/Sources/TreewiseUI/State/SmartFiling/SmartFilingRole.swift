import Foundation
import TreewiseCore
import TreewiseFileSystem

/// What Smart Filing does with a folder, for the details pane (ADR 0188).
public struct SmartFilingRole: Hashable, Sendable {
    /// How Treewise learns from the folder, or that it does not.
    public enum Learning: Hashable, Sendable {
        /// It is read: the user pointed at it, or at a folder above it.
        case learnsFrom
        /// It is left out, itself or with one it is in; as its documents look like copies, or
        /// as the user chose.
        case leftOut(asCopies: Bool)
    }

    /// Whether Treewise watches it for files to propose a folder for.
    public var isWatched = false
    /// How Treewise learns from it, nil where it does not.
    public var learning: Learning?
}

extension SmartFilingKeeper {
    /// What Smart Filing does with `folder`: nothing where no add-on for it works, and nothing
    /// is said of a year too old to be read.
    public func role(of folder: FileItem.ID) -> SmartFilingRole {
        guard isWorking else { return SmartFilingRole() }
        let path = Self.components(folder.rawValue)
        return SmartFilingRole(
            isWatched: watched.contains { Self.components($0.path) == path },
            learning: learning(from: folder.rawValue))
    }

    private func learning(from folder: String) -> SmartFilingRole.Learning? {
        let path = Self.components(folder)
        for learned in learned {
            let outer = Self.components(learned.folder.path)
            if path == outer { return .learnsFrom }
            guard Self.isBelow(path, outer) else { continue }
            let below = Array(Self.names(folder).dropFirst(outer.count))
            let source = learned.folder.source
            let scope = scopes[learned.id] ?? SmartFilingScope(source, folders: [below])
            let marked = scope.marked(below)
            if SmartFilingScope.leaves(out: marked, in: source) {
                let copies = source.copies.intersection(source.leftOut)
                return .leftOut(asCopies: copies.contains { marked.starts(with: $0) })
            }
            return scope.reads(below) ? .learnsFrom : nil
        }
        return nil
    }
}

/// The words for what Smart Filing does with a folder.
public enum SmartFilingRoleText {
    /// A line for each thing it does, none where it does nothing.
    public static func lines(_ role: SmartFilingRole) -> [String] {
        var lines: [String] = []
        if role.isWatched {
            lines.append(String(localized: "Treewise watches this folder", bundle: .module))
        }
        switch role.learning {
        case .learnsFrom:
            lines.append(String(localized: "Treewise learns from this folder", bundle: .module))
        case .leftOut(asCopies: true):
            lines.append(
                String(
                    localized:
                        "Treewise does not learn from this folder: its documents look like copies",
                    bundle: .module))
        case .leftOut(asCopies: false):
            lines.append(
                String(localized: "Treewise does not learn from this folder", bundle: .module))
        case nil: break
        }
        return lines
    }
}
