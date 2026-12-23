/// A folder's pattern given to the template it came from and to the same folder in other
/// years, and found again in the template (ADR 0198).
extension FolderNameSettings {
    /// The pattern the folder gives its names: that of the first add-on on that has one, as
    /// `FolderSettings.keptPattern`; nil where none has.
    public var pattern: String? { enabledModules.lazy.compactMap { patterns[$0] }.first }
}

extension FolderTree {
    /// The path of the folder of this template that makes the folder at `path` on disk below
    /// its root, with the names the template gives them; nil when it makes none there. A name
    /// is compared as made for `year`, as the file system compares names, and a repeating
    /// folder is found from each folder it makes (ADR 0100).
    public func path(ofDiskPath path: [String], year: Int?) -> [String]? {
        guard let first = path.first else { return [] }
        let values = FolderTemplateValues(year: year)
        for folder in folders
        where folder.made(with: values).contains(where: { Self.isSame($0.name, first) }) {
            if let rest = folder.path(ofDiskPath: Array(path.dropFirst()), year: year) {
                return [folder.name] + rest
            }
        }
        return nil
    }
}

extension FolderSettings {
    /// Takes the name settings of another folder, keeping the rest of these: which add-ons
    /// are on, their order and their patterns. The links to saved patterns go, as these
    /// patterns were not picked here.
    public mutating func take(_ names: FolderNameSettings) {
        enabledModules = names.enabledModules
        moduleOrder = names.moduleOrder
        templates = names.patterns
        savedPatternLinks = [:]
    }

    /// Takes back what `take` changed, as `before` had it; nil for a folder that had no
    /// settings, which is then as one never reviewed. The rest of these settings stay.
    public mutating func takeBack(_ before: FolderSettings?) {
        enabledModules = before?.enabledModules ?? []
        moduleOrder = before?.moduleOrder ?? []
        templates = before?.templates ?? [:]
        savedPatternLinks = before?.savedPatternLinks ?? [:]
    }
}
