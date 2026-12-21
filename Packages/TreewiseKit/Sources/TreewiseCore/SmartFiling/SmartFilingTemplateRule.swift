/// Whether a folder that is not there yet may be proposed: only where a folder template has it
/// in a year, so that Treewise makes no folder nobody asked for (ADR 0185).
public enum SmartFilingTemplateRule {
    /// Whether one of `templates` for a year's folder holds the folder at `path`, the folders
    /// below one pointed at, of the year `year`.
    public static func has(_ path: [String], of year: Int?, in templates: [FolderTemplate])
        -> Bool
    {
        folder(path, of: year, in: templates) != nil
    }

    /// The folder at `path` as the first of `templates` for a year's folder that holds it
    /// makes it in `year`, with the name settings it gives the folder (ADR 0101, ADR 0189);
    /// nil where none holds it.
    public static func folder(_ path: [String], of year: Int?, in templates: [FolderTemplate])
        -> FolderTree?
    {
        guard let year, let index = path.firstIndex(of: String(year)) else { return nil }
        let below = path[(index + 1)...].map(ConflictResolver.comparisonKey)
        for template in templates where template.isRootedAtYear {
            if let folder = folder(below, in: template.root.filling(year: year)) {
                return folder
            }
        }
        return nil
    }

    private static func folder(_ names: [String], in root: FolderTree) -> FolderTree? {
        var folder = root
        for name in names {
            guard
                let next = folder.folders.first(where: {
                    ConflictResolver.comparisonKey($0.name) == name
                })
            else { return nil }
            folder = next
        }
        return folder
    }
}
