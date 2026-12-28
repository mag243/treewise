import Foundation
import TreewiseCore

/// A pattern of a folder saved to the template the folder came from, with the folders that
/// change along and those that keep their own (ADR 0198).
@MainActor
public final class SaveToTemplateModel {
    /// The folder.
    public let folder: FileItem
    /// Its name settings, which the template gets.
    public let names: FolderNameSettings
    /// The other folders that follow the template's pattern, by path.
    public let following: [FileItem.ID]
    /// The other folders that have a pattern of their own, by path.
    public let own: [FileItem.ID]
    private let place: FollowedTemplate
    private let undo = SettingsUndo()

    /// The template's name.
    public var templateName: String { place.template.name }

    /// The pattern `names` of `folder`, which is at `place` in its template, with every
    /// folder that came from the same place, as `FolderSettingsStoring.folders` finds them.
    init(
        folder: FileItem, names: FolderNameSettings, at place: FollowedTemplate,
        among found: (following: [FileItem.ID], own: [FileItem.ID])
    ) {
        self.folder = folder
        self.names = names
        self.place = place
        following = found.following.filter { $0 != folder.id }
        own = found.own.filter { $0 != folder.id }
    }

    /// Saves the pattern to the template and lets the folder follow it, with one Undo.
    public func save(
        templates model: FolderTemplatesModel, settings: any FolderSettingsStoring,
        undoManager: UndoManager?
    ) async {
        await model.load()
        // As it is now: the template may have changed since the question was asked.
        guard let original = model.templates.first(where: { $0.id == place.template.id }),
            original.root.folder(at: place.path) != nil
        else { return }
        await settings.dropCopies(of: [original])
        var changed = original
        changed.root = original.root.settingNames(names, at: place.path)
        let (path, names) = (folder.id.rawValue, names)
        let before = await settings.settings(forFolderAt: path)
        let step = UndoAlongside(
            undo: {
                await model.replace([original])
                guard var kept = await settings.settings(forFolderAt: path) else { return }
                kept.takeBack(before)
                await settings.save(kept, forFolderAt: path)
            },
            redo: { [changed] in
                await model.replace([changed])
                if var kept = await settings.settings(forFolderAt: path), kept.isReviewed {
                    kept.leave(to: names)
                    await settings.save(kept, forFolderAt: path)
                }
                await settings.dropCopies(of: [changed])
            })
        await step.redo()
        undo.register(
            step, named: String(localized: "Save to Template", bundle: .module), undoManager)
    }

    /// Waits until an Undo or Redo under way has changed what is kept.
    public func waitForUndo() async { await undo.wait() }
}

/// Undo of a change of what Treewise keeps, one step after another.
@MainActor
final class SettingsUndo {
    private var changing: Task<Void, Never>?

    /// Registers `step`, done already, as one Undo named `name`.
    func register(_ step: UndoAlongside, named name: String, _ undoManager: UndoManager?) {
        guard let undoManager else { return }
        // An undo manager keeps no target alive, and the sheet that made this one is gone by
        // then: the step itself holds it.
        undoManager.registerUndo(withTarget: self) { [undo = self] _ in
            let earlier = undo.changing
            undo.changing = Task {
                await earlier?.value
                await step.undo()
            }
            undo.register(step.reversed, named: name, undoManager)
        }
        undoManager.setActionName(name)
    }

    func wait() async { await changing?.value }
}
