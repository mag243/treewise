/// Whether a folder that is not there yet may be proposed: only where a folder template has it
/// in a year, so that Treewise makes no folder nobody asked for (ADR 0185).
public enum SmartFilingTemplateRule {
    /// Whether one of `templates` for a year's folder holds the folder at `path`, the folders
    /// below one pointed at, of the year `year`.
    public static func has(_ path: [String], of year: Int?, in templates: [FolderTemplate])
        -> Bool
    {
        guard let year, let index = path.firstIndex(of: String(year)) else { return false }
        let below = path[(index + 1)...].map(ConflictResolver.comparisonKey)
        return templates.contains { template in
            guard template.isRootedAtYear else { return false }
            var folder = template.root.filling(year: year)
            for name in below {
                guard
                    let next = folder.folders.first(where: {
                        ConflictResolver.comparisonKey($0.name) == name
                    })
                else { return false }
                folder = next
            }
            return true
        }
    }
}
