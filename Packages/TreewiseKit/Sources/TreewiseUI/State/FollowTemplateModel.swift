import Foundation
import Observation
import TreewiseCore

/// Where folders and what Treewise keeps of them are read to link them to a template.
public struct TemplateLinks: Sendable {
    let fileSystem: any FileSystemProviding
    let settings: any FolderSettingsStoring
    /// Every template there is.
    let templates: [FolderTemplate]

    /// Links to `templates` of folders of `fileSystem`, kept in `settings`.
    public init(
        fileSystem: any FileSystemProviding, settings: any FolderSettingsStoring,
        templates: [FolderTemplate]
    ) {
        self.fileSystem = fileSystem
        self.settings = settings
        self.templates = templates
    }
}

/// The existing folders beside one that fit a template and follow none, for the user to let
/// them follow it too (ADR 0199): none is checked until the user does.
@MainActor
@Observable
public final class FoldersThatFit {
    /// A folder that fits.
    public struct Place: Identifiable, Hashable, Sendable {
        /// The folder.
        public let id: FileItem.ID
        /// Its name.
        public let name: String
        /// The names of the folders in it that keep a pattern of their own where the template
        /// has one.
        public let keepingOwn: [String]
    }

    /// How many are checked, for the one checkbox above the list.
    public enum Checked: Hashable, Sendable {
        case none, some, every
    }

    /// The folders, by name.
    public let places: [Place]
    /// Those the user checked.
    public var checked: Set<FileItem.ID> = []

    init(_ places: [Place]) { self.places = places }

    /// Whether none, some or every folder is checked.
    public var all: Checked {
        if checked.isEmpty { return .none }
        return checked.count == places.count ? .every : .some
    }

    /// Checks every folder, or none.
    public func setAll(_ isOn: Bool) { checked = isOn ? Set(places.map(\.id)) : [] }

    /// The folders in `parent` that fit `template` and follow no template, without `folder`.
    public static func find(
        in parent: FileItem.ID, fitting template: FolderTemplate,
        without folder: FileItem.ID? = nil, links: TemplateLinks
    ) async -> FoldersThatFit {
        let settings = links.settings
        let ids = Set(links.templates.map(\.id))
        var places: [Place] = []
        let folders = ((try? await links.fileSystem.contents(of: parent)) ?? []).filter {
            $0.kind == .folder && !$0.isHidden && $0.id != folder
        }
        for folder in folders {
            let kept = await settings.settings(forFolderAt: folder.id.rawValue)?.madeFrom ?? []
            // Its name is asked first, as reading its folders takes the disk.
            guard !kept.contains(where: ids.contains), template.canBeNamed(folder.name),
                let tree = try? await links.fileSystem.folderTree(of: folder), template.fits(tree)
            else { continue }
            places.append(
                Place(
                    id: folder.id, name: folder.name,
                    keepingOwn: await keepingOwn(folder.id, template: template, settings)))
        }
        return FoldersThatFit(
            places.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
    }

    /// The names of the folders below `root` with a pattern of their own that differs from
    /// the template's.
    static func keepingOwn(
        _ root: FileItem.ID, template: FolderTemplate, _ settings: any FolderSettingsStoring
    ) async -> [String] {
        var names: [String] = []
        for (folder, given) in template.namedFolders(below: root) {
            let kept = await settings.settings(forFolderAt: folder.rawValue)
            guard kept?.keptPattern != nil, kept?.follows(given) == false else { continue }
            names.append(folder.rawValue.split(separator: "/").last.map(String.init) ?? "")
        }
        return names.sorted()
    }

    /// Lets the folders checked follow `template` too; those of a new folder's sheet.
    public func follow(
        _ template: FolderTemplate, settings: any FolderSettingsStoring, undoManager: UndoManager?
    ) async {
        await FollowTemplateModel.link(
            places.map(\.id).filter(checked.contains), to: template, settings: settings,
            undo: SettingsUndo(), undoManager: undoManager)
    }
}

/// Follow Template on a folder: what changes, and the folders beside it that fit too (ADR
/// 0199).
@MainActor
@Observable
public final class FollowTemplateModel {
    /// The folder the user chose.
    public let folder: FileItem
    /// The template it is to follow.
    public let template: FolderTemplate
    /// The template it follows now.
    public let followed: FolderTemplate?
    /// The folders of the template it lacks, which are not made.
    public let lacking: [[String]]
    /// The names of the folders in it that get the template's pattern.
    public let getting: [String]
    /// The names of the folders in it that keep their own.
    public let keepingOwn: [String]
    /// The folders beside it that fit and follow none.
    public let beside: FoldersThatFit
    @ObservationIgnored private let undo = SettingsUndo()

    private init(
        folder: FileItem, template: FolderTemplate, followed: FolderTemplate?, tree: FolderTree,
        keepingOwn: [String], beside: FoldersThatFit
    ) {
        self.folder = folder
        self.template = template
        self.followed = followed
        self.keepingOwn = keepingOwn
        self.beside = beside
        lacking = template.foldersLacking(in: tree)
        getting = template.namedFolders(in: tree).filter { !keepingOwn.contains($0) }
    }

    /// The model for `folder` and `template`; nil when the folder cannot be read.
    public static func make(
        for folder: FileItem, template: FolderTemplate, links: TemplateLinks
    ) async -> FollowTemplateModel? {
        let (settings, templates) = (links.settings, links.templates)
        guard let tree = try? await links.fileSystem.folderTree(of: folder) else { return nil }
        let ids = await settings.settings(forFolderAt: folder.id.rawValue)?.madeFrom ?? []
        let followed = ids.reversed().lazy.compactMap { id in templates.first { $0.id == id } }
            .first
        var beside = FoldersThatFit([])
        if let parent = folder.parentID {
            beside = await FoldersThatFit.find(
                in: parent, fitting: template, without: folder.id, links: links)
        }
        return FollowTemplateModel(
            folder: folder, template: template,
            followed: followed?.id == template.id ? nil : followed, tree: tree,
            keepingOwn: await FoldersThatFit.keepingOwn(folder.id, template: template, settings),
            beside: beside)
    }

    /// Follow Template: links the folder and those checked beside it, with one Undo.
    public func follow(settings: any FolderSettingsStoring, undoManager: UndoManager?) async {
        let folders = [folder.id] + beside.places.map(\.id).filter(beside.checked.contains)
        await Self.link(
            folders, to: template, settings: settings, undo: undo, undoManager: undoManager)
    }

    static func link(
        _ folders: [FileItem.ID], to template: FolderTemplate,
        settings: any FolderSettingsStoring, undo: SettingsUndo, undoManager: UndoManager?
    ) async {
        guard !folders.isEmpty else { return }
        var before: [FileItem.ID: [String]] = [:]
        for folder in folders {
            before[folder] = await settings.settings(forFolderAt: folder.rawValue)?.madeFrom ?? []
        }
        let had = before
        let step = UndoAlongside(
            undo: {
                for folder in folders { await settings.setMadeFrom(had[folder] ?? [], of: folder) }
            },
            redo: {
                for folder in folders {
                    let others = (had[folder] ?? []).filter { $0 != template.id }
                    await settings.setMadeFrom(others + [template.id], of: folder)
                }
            })
        await step.redo()
        undo.register(
            step, named: String(localized: "Follow Template", bundle: .module), undoManager)
    }

    /// Stop Following: takes the link away, and gives the folders in it the patterns they
    /// had, with Undo.
    public static func stop(
        _ folder: FileItem.ID, following template: FolderTemplate, links: TemplateLinks,
        undoManager: UndoManager?
    ) async {
        await stop(
            folder, following: template, links: links, undo: SettingsUndo(),
            undoManager: undoManager)
    }

    static func stop(
        _ folder: FileItem.ID, following template: FolderTemplate, links: TemplateLinks,
        undo: SettingsUndo, undoManager: UndoManager?
    ) async {
        let (settings, fileSystem) = (links.settings, links.fileSystem)
        let had = await settings.settings(forFolderAt: folder.rawValue)?.madeFrom ?? []
        let step = UndoAlongside(
            undo: {
                await settings.setMadeFrom(had, of: folder)
                await settings.dropCopies(of: [template])
            },
            redo: {
                await settings.keepPatterns(
                    below: folder, of: template,
                    isThere: { await (try? fileSystem.item(at: $0)) != nil })
                await settings.setMadeFrom(had.filter { $0 != template.id }, of: folder)
            })
        await step.redo()
        undo.register(
            step, named: String(localized: "Stop Following", bundle: .module), undoManager)
    }

    /// Waits until an Undo or Redo under way has changed what is kept.
    func waitForUndo() async { await undo.wait() }
}

extension FolderSettingsStoring {
    /// Keeps `ids` as the templates `folder` came from, the one used last last.
    fileprivate func setMadeFrom(_ ids: [String], of folder: FileItem.ID) async {
        var kept =
            await settings(forFolderAt: folder.rawValue)
            ?? FolderSettings(enabledModules: [], templates: [:])
        kept.madeFrom = ids
        await save(kept, forFolderAt: folder.rawValue)
    }
}
