import Foundation
import TreewiseCore

/// A folder's pattern edited in the template itself (ADR 0198).
extension FolderTemplatesModel {
    /// Gives the folder at `path` the pattern `text` for the folders made from it, with
    /// Undo: for the add-on whose pattern shows, the first that is on, or `newAddOn`, the
    /// one a new folder has on, when it has no name settings. A pattern whose form has a
    /// problem is not taken, and returns it.
    @discardableResult
    public func setPattern(
        _ text: String, at path: [String], of id: String, newAddOn: String,
        undoManager: UndoManager?
    ) async -> NameTemplate.Problem? {
        let text = text.trimmingCharacters(in: .whitespaces)
        if let problem = NameTemplate.problemInForm(of: text) { return problem }
        guard let folder = templates.first(where: { $0.id == id })?.root.folder(at: path),
            folder.names?.pattern != text
        else { return nil }
        let changed = Self.names(folder.names, taking: text, newAddOn: newAddOn)
        await edit(id, at: [path], named: "Edit Name Pattern", undoManager: undoManager) { tree in
            (tree.settingNames(changed, at: path), path)
        }
        return nil
    }

    /// What the sheet of a template's folder does with the folder's pattern (ADR 0211).
    public enum PatternChange: Hashable, Sendable {
        /// Leaves it as it is.
        case keep
        /// Takes this one, as `setPattern` does.
        case set(String)
        /// Takes the folder's name settings off, as `removeNames` does.
        case remove
    }

    /// The name and the pattern a template's folder gets together.
    public struct FolderChange: Hashable, Sendable {
        let name: String
        let pattern: PatternChange
        /// The add-on a new folder has on, for a folder without name settings.
        let newAddOn: String

        /// A change to `name` and `pattern`.
        public init(name: String, pattern: PatternChange, newAddOn: String) {
            self.name = name
            self.pattern = pattern
            self.newAddOn = newAddOn
        }
    }

    /// Changes the name of the folder at `path` and its pattern together, with one Undo.
    /// A pattern whose form has a problem changes nothing, and returns it.
    @discardableResult
    public func changeFolder(
        _ path: [String], of id: String, to wanted: FolderChange, undoManager: UndoManager?
    ) async -> NameTemplate.Problem? {
        problem = nil
        let name = wanted.name
        var change = wanted.pattern
        if case .set(let typed) = change {
            let text = typed.trimmingCharacters(in: .whitespaces)
            if let problem = NameTemplate.problemInForm(of: text) { return problem }
            change = .set(text)
        }
        guard let folder = templates.first(where: { $0.id == id })?.root.folder(at: path),
            folder.name != name || change != .keep
        else { return nil }
        await edit(id, at: [path], named: "Edit Folder", undoManager: undoManager) { root in
            var (tree, path) = (root, path)
            if folder.name != name {
                (tree, path) = try tree.renaming(path, to: FileName.onOneLine(name))
            }
            switch change {
            case .keep: break
            case .set(let text):
                let names = Self.names(folder.names, taking: text, newAddOn: wanted.newAddOn)
                tree = tree.settingNames(names, at: path)
            case .remove: tree = tree.removingNames(at: path)
            }
            return (tree, path)
        }
        return nil
    }

    /// `names` with the pattern `text` for the add-on whose pattern shows, the first that is
    /// on, or `newAddOn` without name settings; what other add-ons keep stays.
    nonisolated private static func names(
        _ names: FolderNameSettings?, taking text: String, newAddOn: String
    ) -> FolderNameSettings {
        var names =
            names
            ?? FolderNameSettings(enabledModules: [newAddOn], moduleOrder: [], patterns: [:])
        let addOn =
            names.enabledModules.first { names.patterns[$0] != nil } ?? names.enabledModules.first
            ?? newAddOn
        names.patterns[addOn] = text
        return names
    }
}
