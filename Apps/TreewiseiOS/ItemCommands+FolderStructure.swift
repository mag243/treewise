import Foundation
import TreewiseCore

/// Folder Structure ▸ in a folder's menu, as on the Mac (ADR 0091, ADR 0099, ADR 0142): New
/// Folders from Template ▸ with the saved templates, Save as Template…, Copy Structure,
/// once one is copied Paste Structure…, and Follow Template ▸ (ADR 0199).
extension ItemCommands {
    /// The submenu for a folder the menu is on.
    static func folderStructureCommands(_ item: FileItem, _ actions: ItemActions)
        -> [[ItemCommand]]
    {
        guard item.kind == .folder, !item.id.isInsideArchive,
            let structure = actions.folderStructure
        else { return [] }
        let folder = item.id
        var commands = [
            newFolders(in: folder, isEnabled: true, structure, actions),
            ItemCommand(
                title: String(localized: "Save as Template…"), symbol: "square.and.arrow.down",
                perform: { structure(.save(folder)) }),
            ItemCommand(
                title: String(localized: "Copy Structure"), symbol: "doc.on.doc",
                perform: { structure(.copy(folder)) }),
        ]
        commands += paste(in: folder, isEnabled: true, structure, actions)
        commands += follow(item, structure, actions)
        return [[submenu(commands)]]
    }

    /// The submenu for the folder shown, from a long press on empty space: New Folders from
    /// Template ▸ and Paste Structure…, as the Mac's.
    static func shownFolderStructureCommands(_ actions: ItemActions) -> [[ItemCommand]] {
        guard let structure = actions.folderStructure, let folder = actions.shownFolder else {
            return []
        }
        let isEnabled = actions.canAddItems
        let commands =
            [newFolders(in: folder, isEnabled: isEnabled, structure, actions)]
            + paste(in: folder, isEnabled: isEnabled, structure, actions)
        return [[submenu(commands)]]
    }

    private static func submenu(_ commands: [ItemCommand]) -> ItemCommand {
        .submenu(
            String(localized: "Folder Structure"), symbol: "folder.badge.gearshape", commands)
    }

    /// New Folders from Template ▸, with each saved template, or No Templates greyed.
    private static func newFolders(
        in folder: FileItem.ID, isEnabled: Bool,
        _ structure: @escaping (FolderStructureRequest) -> Void, _ actions: ItemActions
    ) -> ItemCommand {
        var templates = actions.templates.map { template in
            ItemCommand(
                title: template.name, symbol: "folder", isEnabled: isEnabled,
                perform: { structure(.newFolders(.template(template, in: folder))) })
        }
        if templates.isEmpty {
            templates = [
                ItemCommand(
                    title: String(localized: "No Templates"), symbol: "folder",
                    isEnabled: false, perform: {})
            ]
        }
        return .submenu(
            String(localized: "New Folders from Template"), symbol: "folder.badge.plus",
            templates)
    }

    /// Follow Template ▸ with the templates that fit the folder first, then the others, the
    /// one it follows ticked, and Stop Following (ADR 0199); none without templates.
    private static func follow(
        _ folder: FileItem, _ structure: @escaping (FolderStructureRequest) -> Void,
        _ actions: ItemActions
    ) -> [ItemCommand] {
        let templates = actions.templates
        guard !templates.isEmpty else { return [] }
        let followed = actions.followed(by: folder.id)
        func commands(_ templates: [FolderTemplate]) -> [ItemCommand] {
            templates.map { template in
                ItemCommand(
                    title: template.name + "…", symbol: "folder",
                    perform: { structure(.follow(folder, template)) },
                    isOn: template.id == followed?.id)
            }
        }
        let stop = followed.map { template in
            ItemCommand(
                title: String(localized: "Stop Following “\(template.name)”"),
                symbol: "xmark.circle",
                perform: { actions.stop(folder.id, following: template) })
        }
        var command = ItemCommand.submenu(
            String(localized: "Follow Template"), symbol: "link",
            commands(templates) + [stop].compactMap(\.self))
        command.read = {
            let fitting = await actions.templates(fitting: folder)
            let others = templates.filter { template in
                !fitting.contains { $0.id == template.id }
            }
            let titles =
                fitting.isEmpty
                ? ["", ""]
                : [
                    String(localized: "Fits This Folder"), String(localized: "Other Templates"),
                ]
            return [
                ItemCommand.Group(title: titles[0], commands: commands(fitting)),
                ItemCommand.Group(title: titles[1], commands: commands(others)),
                ItemCommand.Group(title: "", commands: [stop].compactMap(\.self)),
            ].filter { !$0.commands.isEmpty }
        }
        return [command]
    }

    /// Paste Structure…, only while a structure is copied.
    private static func paste(
        in folder: FileItem.ID, isEnabled: Bool,
        _ structure: @escaping (FolderStructureRequest) -> Void, _ actions: ItemActions
    ) -> [ItemCommand] {
        guard let copied = actions.copiedStructure else { return [] }
        return [
            ItemCommand(
                title: String(localized: "Paste Structure…"), symbol: "doc.on.clipboard",
                isEnabled: isEnabled,
                perform: { structure(.newFolders(.pasted(copied, in: folder))) })
        ]
    }

    /// Rename in All Years…, beside Rename, on a folder inside a year's own folder (ADR 0139).
    static func renameInAllYearsCommands(_ item: FileItem, _ actions: ItemActions)
        -> [ItemCommand]
    {
        guard item.kind == .folder, !item.id.isInsideArchive,
            YearFolders.place(of: item.id) != nil, let structure = actions.folderStructure
        else { return [] }
        return [
            ItemCommand(
                title: String(localized: "Rename in All Years…"),
                symbol: "pencil.and.list.clipboard", isEnabled: item.canBeRenamedOrTrashed,
                perform: { structure(.renameInAllYears(item)) })
        ]
    }
}
