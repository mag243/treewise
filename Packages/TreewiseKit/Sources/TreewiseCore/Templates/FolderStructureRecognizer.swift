import Foundation

/// Recognizes the fields in a folder's tree as it is saved as a template (ADR 0091,
/// ADR 0100, ADR 0160, ADR 0181): a year folder and the year in the names below it become
/// `{year}`, year folders side by side one `{year}`,
/// then folders that differ only in a month, quarter or half become one repeating folder.
/// Each folder keeps its name settings (ADR 0101).
public enum FolderStructureRecognizer {
    /// The template of `tree`: a year folder becomes `{year}`, and so does that year in the
    /// names below it up to the next year folder, starting with `yearAbove`, the year in the
    /// path above the tree, as `2026` for `…/2026/Tax`; then the repeats are recognized.
    public static func template(of tree: FolderTree, yearAbove: Int?) -> FolderTree {
        RepeatRecognizer.recognizing(in: years(in: tree, year: yearAbove))
    }

    private static func years(in tree: FolderTree, year above: Int?) -> FolderTree {
        if let year = YearFolders.year(named: tree.name) {
            return FolderTree(
                name: FolderTree.yearField,
                folders: together(tree.folders.map { years(in: $0, year: year) }),
                names: tree.names)
        }
        return FolderTree(
            name: above.map { replacing($0, in: tree.name) } ?? tree.name,
            folders: together(tree.folders.map { years(in: $0, year: above) }),
            names: tree.names)
    }

    /// `folders` with those that got the same name taken together, as year folders side by
    /// side are one `{year}` holding the folders of them all (ADR 0181); folders that all
    /// differ are kept as they are.
    private static func together(_ folders: [FolderTree]) -> [FolderTree] {
        Set(folders.map(\.name)).count == folders.count ? folders : RepeatRecognizer.merged(folders)
    }

    /// `name` with `year` as `{year}` where it stands as a number of its own, not as part of
    /// a longer one.
    private static func replacing(_ year: Int, in name: String) -> String {
        let pattern = "(?<![0-9])\(year)(?![0-9])"
        return name.replacingOccurrences(
            of: pattern, with: FolderTree.yearField, options: .regularExpression)
    }
}
