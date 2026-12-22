/// Keeps a folder left out when it is renamed (ADR 0189): the folders a line of
/// `SmartFilingSource.leftOut` stands for are known by their file identifiers, and the line
/// follows a new name.
public enum SmartFilingLeftOutRenames {
    /// The folders left out, by their file identifiers, with the lines each stands under: the
    /// one by its name now, and one by a name before while the settings still hold that, as
    /// learning can stop before they are changed.
    public typealias Known = [SmartFilingFile.Key: Set<[String]>]

    /// `source` with each line whose folder was renamed written by the new name, and the
    /// folders its lines stand for now. A line stays while a folder still has its name, as
    /// in another year.
    public static func follow(
        _ source: SmartFilingSource, in tree: SmartFilingTree, known: Known
    ) -> (source: SmartFilingSource, known: Known) {
        let scope = SmartFilingScope(source, folders: tree.folders)
        let settings = source.leftOut
        var source = source
        var lineNow: [SmartFilingFile.Key: [String]] = [:]
        for (path, key) in tree.folderKeys { lineNow[key] = scope.marked(path) }
        let linesThere = Set(tree.folders.map(scope.marked))
        for (key, lines) in known {
            guard let now = lineNow[key] else { continue }
            for line in lines where settings.contains(line) && line != now {
                source.leftOut.insert(now)
                if !linesThere.contains(line) { source.leftOut.remove(line) }
            }
        }
        let standing = lineNow.filter { source.leftOut.contains($0.value) }.map { key, now in
            (key, (known[key] ?? []).intersection(settings).union([now]))
        }
        return (source, Dictionary(uniqueKeysWithValues: standing))
    }
}
