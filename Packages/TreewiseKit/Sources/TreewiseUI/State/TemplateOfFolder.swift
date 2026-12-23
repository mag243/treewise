import TreewiseCore

/// The templates a folder came from, with its place in each (ADR 0198): those kept by the
/// nearest folder at or above it that was made from one (ADR 0141), or else those rooted at
/// `{year}` that hold the folder at its place below its year's folder.
struct TemplateOfFolder: Sendable {
    /// The folder in one template.
    struct Place: Sendable {
        let template: FolderTemplate
        /// Its path below the template's root, with the names the template gives.
        let path: [String]

        /// The name settings the template has for it.
        var names: FolderNameSettings? { template.root.folder(at: path)?.names }
    }

    /// The places, the template used last first.
    let places: [Place]
    /// Whether no folder says which of several templates it is.
    let isOneOfSeveralGuessed: Bool

    /// The template to go back to: the one used last, or the only one guessed.
    var template: Place? { isOneOfSeveralGuessed ? nil : places.first }

    /// Finds the templates of `folder` among `templates`.
    static func find(
        _ folder: FileItem.ID, among templates: [FolderTemplate],
        settings: any FolderSettingsStoring
    ) async -> TemplateOfFolder {
        var parts = folder.rawValue.split(separator: "/", omittingEmptySubsequences: false)
            .map(String.init)
        var path: [String] = []
        while let name = parts.last, !name.isEmpty {
            let root = FileItem.ID(parts.joined(separator: "/"))
            let ids = await settings.settings(forFolderAt: root.rawValue)?.madeFrom ?? []
            let made = ids.reversed().compactMap { id in templates.first { $0.id == id } }
            let places = Self.places(at: path, in: made, year: YearFolders.year(of: root))
            if !places.isEmpty {
                return TemplateOfFolder(places: places, isOneOfSeveralGuessed: false)
            }
            path.insert(name, at: 0)
            parts.removeLast()
        }
        guard let (year, below) = YearFolders.placeOrYear(of: folder) else {
            return TemplateOfFolder(places: [], isOneOfSeveralGuessed: false)
        }
        let guessed = Self.places(
            at: below, in: templates.filter(\.isRootedAtYear), year: YearFolders.ownYear(of: year))
        return TemplateOfFolder(places: guessed, isOneOfSeveralGuessed: guessed.count > 1)
    }

    private static func places(at path: [String], in templates: [FolderTemplate], year: Int?)
        -> [Place]
    {
        templates.compactMap { template in
            template.root.path(ofDiskPath: path, year: year).map {
                Place(template: template, path: $0)
            }
        }
    }
}
