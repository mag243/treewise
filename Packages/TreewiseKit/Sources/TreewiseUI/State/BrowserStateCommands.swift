import TreewiseCore

/// A user's command offered for what was clicked, filled in where it runs (ADR 0155).
public struct OfferedCommand: Hashable, Sendable {
    /// The command as the user keeps it.
    public let command: CustomCommand
    /// The path of the folder it runs in.
    public let folder: String
    /// What the shell runs: the command with its keywords filled in, each value quoted.
    public let line: String
    /// Whether it is the default, which ⌥⌃⌘T runs.
    public let isDefault: Bool
}

/// What Commands ▸ offers (ADR 0155).
extension BrowserState {
    /// The commands that apply to `items`, the items clicked or, with none, the folder shown,
    /// in the order of Settings, filled in for `day`. Left out are a command with a problem;
    /// one whose scope does not match; one whose program is in `missing`; one with
    /// `{selection}` with nothing clicked or in This Mac; one with `{repo}` where the folder
    /// it runs in is in no repository, or while git status is off; and every command where
    /// Open in Terminal has no folder, as This Mac without a volume selected.
    public func offeredCommands(
        for items: [FileItem], missing: Set<String> = [], on day: FolderTemplateValues.Day
    ) -> [OfferedCommand] {
        let shown = layout.focusedPane.activeTab.folder
        guard let shownPath = shown.diskPath, let openFolder = terminalFolder(for: items)?.diskPath
        else { return [] }
        let scoped =
            items.isEmpty
            ? [CommandScope.Item(name: Self.name(of: shownPath), isFolder: true)]
            : items.map { CommandScope.Item(name: $0.name, isFolder: $0.isContainer) }
        let commands = settings.customCommands
        return commands.commands.compactMap { command in
            let text = command.text
            guard command.scope.applies(to: scoped),
                text.programs.allSatisfy({ !missing.contains($0) }),
                !(text.usesSelection && shown == .computer)
            else { return nil }
            let folder = text.usesSelection ? shownPath : openFolder
            let repository =
                text.usesRepository
                ? gitStatus?.repositoryTop(holding: FileItem.ID(folder))?.diskPath : nil
            let values = CommandValues(
                folder: folder, selection: items.compactMap(\.id.diskPath),
                repository: repository, day: day)
            guard let line = text.filled(with: values) else { return nil }
            return OfferedCommand(
                command: command, folder: values.folder, line: line,
                isDefault: command.id == commands.defaultCommand?.id)
        }
    }

    private static func name(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }
}
