/// Keeps what modules found in files' contents, so a file is not read again (ADR 0059).
public protocol ContentValuesKeeping: Sendable {
    /// What `module` found in `item` reading `pages` pages, if kept and still current.
    func values(of item: FileItem, module: String, pages: Int) async
        -> [String: NameTemplate.Value]?
    /// Keeps what `module` found in `item` reading `pages` pages.
    func keep(
        _ values: [String: NameTemplate.Value], of item: FileItem, module: String, pages: Int
    ) async
}
