/// What a command's keywords are filled in with where it runs (ADR 0155).
public struct CommandValues: Hashable, Sendable {
    /// The full path of the folder the command runs in, for `{folder}`.
    public var folder: String
    /// The full paths of the selected items, for `{selection}`; empty with nothing selected.
    public var selection: [String]
    /// The full path of the top folder of the git repository the folder is in, for
    /// `{repo}`; nil outside a repository.
    public var repository: String?
    /// The day it starts, for `{date}` and `{year}`.
    public var day: FolderTemplateValues.Day
    /// The language a month's name is written in.
    public var language: MonthNames.Language

    /// Values for a command run in `folder`.
    public init(
        folder: String, selection: [String] = [], repository: String? = nil,
        day: FolderTemplateValues.Day, language: MonthNames.Language = .app
    ) {
        self.folder = folder
        self.selection = selection
        self.repository = repository
        self.day = day
        self.language = language
    }
}
