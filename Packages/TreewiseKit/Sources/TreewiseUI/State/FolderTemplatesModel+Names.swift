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
        var names =
            folder.names
            ?? FolderNameSettings(enabledModules: [newAddOn], moduleOrder: [], patterns: [:])
        let addOn =
            names.enabledModules.first { names.patterns[$0] != nil } ?? names.enabledModules.first
            ?? newAddOn
        names.patterns[addOn] = text
        let changed = names
        await edit(id, named: "Change Name Pattern", undoManager: undoManager) { tree in
            (tree.settingNames(changed, at: path), path)
        }
        return nil
    }
}
