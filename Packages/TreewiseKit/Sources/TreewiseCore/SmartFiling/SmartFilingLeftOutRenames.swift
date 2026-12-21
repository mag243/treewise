/// Keeps a folder left out when it is renamed (ADR 0189): the folders a line of
/// `SmartFilingSource.leftOut` stands for are known by their file identifiers, and the line
/// follows a new name.
public enum SmartFilingLeftOutRenames {
    /// The folders left out, by their file identifiers, with the line each stands under.
    public typealias Known = [SmartFilingFile.Key: [String]]

    /// `source` with each line whose folder was renamed written by the new name, and the
    /// folders its lines stand for now. A line stays while a folder still has its name, as
    /// in another year.
    public static func follow(
        _ source: SmartFilingSource, in tree: SmartFilingTree, known: Known
    ) -> (source: SmartFilingSource, known: Known) {
        let scope = SmartFilingScope(source, folders: tree.folders)
        var source = source
        var lineNow: Known = [:]
        for (path, key) in tree.folderKeys { lineNow[key] = scope.marked(path) }
        let linesThere = Set(tree.folders.map(scope.marked))
        for (key, line) in known where source.leftOut.contains(line) {
            guard let now = lineNow[key], now != line else { continue }
            source.leftOut.insert(now)
            if !linesThere.contains(line) { source.leftOut.remove(line) }
        }
        return (source, lineNow.filter { source.leftOut.contains($0.value) })
    }
}
