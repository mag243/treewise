/// The template a folder came from, with the folder's place in it: that of the nearest
/// folder at or above it that was made from one which has this folder (ADR 0141), the one
/// used last. The folder follows its pattern until it has its own (ADR 0198).
public struct FollowedTemplate: Hashable, Sendable {
    /// The template.
    public let template: FolderTemplate
    /// The folder's path below the template's root, with the names the template gives.
    public let path: [String]

    /// The folder at `path` of `template`.
    public init(template: FolderTemplate, path: [String]) {
        self.template = template
        self.path = path
    }

    /// The name settings the template has for the folder.
    public var names: FolderNameSettings? { template.root.folder(at: path)?.names }

    /// A folder at or above another, with the path from it down to that one.
    typealias Above = (root: FileItem.ID, path: [String])

    /// `folder` and every folder above it, which may keep the template it came from.
    public static func foldersAbove(_ folder: FileItem.ID) -> [FileItem.ID] {
        above(folder).map(\.root)
    }

    /// `folder` and every folder above it, nearest first; none for a place in an archive.
    static func above(_ folder: FileItem.ID) -> [Above] {
        guard !folder.isInsideArchive else { return [] }
        var parts = folder.rawValue.split(separator: "/", omittingEmptySubsequences: false)
            .map(String.init)
        var path: [String] = []
        var found: [Above] = []
        while let name = parts.last, !name.isEmpty {
            found.append((FileItem.ID(parts.joined(separator: "/")), path))
            path.insert(name, at: 0)
            parts.removeLast()
        }
        return found
    }

    /// The template of a folder at `place`, whose root was made from the templates `ids`.
    static func at(_ place: Above, madeFrom ids: [String], among templates: [FolderTemplate])
        -> FollowedTemplate?
    {
        let year = YearFolders.year(of: place.root)
        for id in ids.reversed() {
            if let template = templates.first(where: { $0.id == id }),
                let path = template.root.path(ofDiskPath: place.path, year: year)
            {
                return FollowedTemplate(template: template, path: path)
            }
        }
        return nil
    }

    /// The template `folder` came from, with `madeFrom` giving the ids a folder keeps.
    public static func find(
        _ folder: FileItem.ID, among templates: [FolderTemplate],
        madeFrom: (FileItem.ID) -> [String]
    ) -> FollowedTemplate? {
        guard !templates.isEmpty else { return nil }
        for place in above(folder) {
            if let found = at(place, madeFrom: madeFrom(place.root), among: templates) {
                return found
            }
        }
        return nil
    }
}

/// A folder's settings as they count, and the template it came from.
public struct FollowingSettings: Sendable {
    /// The settings: its own, with the template's name settings where it follows them; nil
    /// when it has neither.
    public let settings: FolderSettings?
    /// The template it came from, also when it has a pattern of its own.
    public let template: FollowedTemplate?
    /// Whether its pattern is the template's.
    public let follows: Bool
}

extension FolderSettings {
    /// Whether a folder with these settings follows a template that has `names` for it: it
    /// has no pattern of its own, or the same one.
    public func follows(_ names: FolderNameSettings) -> Bool {
        names.pattern != nil && (keptPattern == nil || keptPattern == names.pattern)
    }

    /// These settings with the pattern of the template followed. The add-ons chosen for the
    /// folder itself stay, as long as one of them can hold the pattern.
    public func following(_ names: FolderNameSettings) -> FolderSettings {
        var followed = self
        followed.templates = names.patterns
        if followed.keptPattern == nil { followed.take(names) }
        return followed
    }

    /// Leaves the pattern to the template followed, and the add-ons too where they are its.
    public mutating func leave(to names: FolderNameSettings) {
        templates = [:]
        savedPatternLinks = [:]
        guard enabledModules == names.enabledModules, moduleOrder == names.moduleOrder else {
            return
        }
        enabledModules = []
        moduleOrder = []
    }
}

extension FolderSettingsStoring {
    /// The settings of `folder` as they count, following its template among `templates`.
    public func settings(of folder: FileItem.ID, following templates: [FolderTemplate]) async
        -> FollowingSettings
    {
        let own = await settings(forFolderAt: folder.rawValue)
        guard let template = await template(of: folder, among: templates) else {
            return FollowingSettings(settings: own, template: nil, follows: false)
        }
        let kept = own ?? FolderSettings(enabledModules: [], templates: [:])
        guard let names = template.names, kept.follows(names) else {
            return FollowingSettings(settings: own, template: template, follows: false)
        }
        return FollowingSettings(
            settings: kept.following(names), template: template, follows: true)
    }

    /// The template `folder` came from.
    public func template(of folder: FileItem.ID, among templates: [FolderTemplate]) async
        -> FollowedTemplate?
    {
        guard !templates.isEmpty else { return nil }
        for place in FollowedTemplate.above(folder) {
            let ids = await settings(forFolderAt: place.root.rawValue)?.madeFrom ?? []
            if let found = FollowedTemplate.at(place, madeFrom: ids, among: templates) {
                return found
            }
        }
        return nil
    }

    /// Lets every folder that keeps the same pattern as its template follow it, as one that
    /// was given a copy (ADR 0101), so a change of the template reaches it.
    public func dropCopies(of templates: [FolderTemplate]) async {
        guard !templates.isEmpty else { return }
        for (path, kept) in await allSettings() where kept.keptPattern != nil {
            // A folder that is not at its last known path is left alone.
            guard let names = await template(of: FileItem.ID(path), among: templates)?.names,
                kept.follows(names), await settings(forFolderAt: path) == kept
            else { continue }
            var following = kept
            following.leave(to: names)
            await save(following, forFolderAt: path)
        }
    }

    /// Gives the folders below `root` that follow `template` its patterns as their own, for
    /// when their link to it goes or it is deleted.
    public func keepPatterns(
        below root: FileItem.ID, of template: FolderTemplate,
        isThere: @Sendable (FileItem.ID) async -> Bool
    ) async {
        let year = YearFolders.year(of: root)
        for (path, names) in template.root.namesByPath {
            for folder in template.root.folders(below: root, madeBy: Array(path.dropFirst()), year)
            where await isThere(folder) {
                let kept =
                    await settings(forFolderAt: folder.rawValue)
                    ?? FolderSettings(enabledModules: [], templates: [:])
                guard kept.follows(names) else { continue }
                await save(kept.following(names), forFolderAt: folder.rawValue)
            }
        }
    }

    /// The folders that came from the template `id` at `path` in it, by their paths: those
    /// that follow its pattern and those that have their own.
    public func folders(
        madeFrom id: String, at path: [String], following templates: [FolderTemplate],
        isThere: @Sendable (FileItem.ID) async -> Bool
    ) async -> (following: [FileItem.ID], own: [FileItem.ID]) {
        guard let template = templates.first(where: { $0.id == id }) else { return ([], []) }
        var following: [FileItem.ID] = []
        var own: [FileItem.ID] = []
        let roots = await allSettings().filter { $0.value.madeFrom.contains(id) }.keys.sorted()
        for root in roots.map({ FileItem.ID($0) }) {
            let year = YearFolders.year(of: root)
            for folder in template.root.folders(below: root, madeBy: path, year)
            where await isThere(folder) {
                let read = await settings(of: folder, following: templates)
                guard read.template?.template.id == id else { continue }
                if read.settings?.keptPattern == nil || read.follows {
                    following.append(folder)
                } else {
                    own.append(folder)
                }
            }
        }
        return (following, own)
    }
}

extension FolderTree {
    /// The folders on disk below `root` that the folder of this template at `path` makes in
    /// `year`: one, or one for each month, quarter or half (ADR 0100).
    func folders(below root: FileItem.ID, madeBy path: [String], _ year: Int?)
        -> [FileItem.ID]
    {
        guard let first = path.first else { return [root] }
        guard let folder = folders.first(where: { $0.name == first }) else { return [] }
        return folder.made(with: FolderTemplateValues(year: year)).flatMap {
            folder.folders(
                below: FileItem.ID(root.rawValue + "/" + $0.name),
                madeBy: Array(path.dropFirst()), year)
        }
    }
}
