import AppKit
import TreewiseCore
import TreewiseUI

/// The name, the command and the scope of the command chosen in Settings › Commands
/// (ADR 0155): the command with its keywords in their colours and Insert Keyword, Applies to
/// with its two lines, and what is wrong with either. The command is kept when the user
/// commits it, with Return, by leaving the field or the command, so a half-typed program is
/// not looked for; the name and the patterns are kept as they are typed, which asks the
/// shell nothing (`CommandAvailability`). With no command chosen, everything is off.
@MainActor
final class CommandEditor: NSObject, NSTextFieldDelegate {
    private static let patternWidth: CGFloat = 260
    private static let noteWidth: CGFloat = 380
    private static let spacing: CGFloat = 8

    private let settings: BrowserSettings
    private let name = NSTextField(string: "")
    private let command = PatternFieldDriver(text: "", marks: CommandEditor.marks(in:))
    private let insertKeyword = NSPopUpButton(frame: .zero, pullsDown: true)
    private let problem = NSTextField(labelWithString: "")
    private let missing = NSTextField(labelWithString: "")
    private lazy var folders = SettingsForm.checkbox("Folders named") { [weak self] _ in
        self?.commitScope()
    }
    private lazy var files = SettingsForm.checkbox("Files named") { [weak self] _ in
        self?.commitScope()
    }
    private let folderNames = NSTextField(string: "")
    private let fileNames = NSTextField(string: "")
    private let scopeProblem = NSTextField(labelWithString: "")
    private var editing: CustomCommand.ID?
    /// Whether a command, or none, was shown yet: the first `edit` always shows.
    private var hasShown = false
    private var text = ""

    init(settings: BrowserSettings) {
        self.settings = settings
        super.init()
        name.setAccessibilityLabel(String(localized: "Name"))
        name.delegate = self
        command.field.setAccessibilityLabel(String(localized: "Command"))
        command.onChange = { [weak self] in self?.typed($0) }
        command.onSubmit = { [weak self] in self?.commit() }
        command.onEndEditing = { [weak self] in self?.commit() }
        for field in [folderNames, fileNames] {
            field.delegate = self
            field.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        }
        folderNames.setAccessibilityLabel(String(localized: "Folder names"))
        fileNames.setAccessibilityLabel(String(localized: "File names"))
        for label in [problem, scopeProblem] {
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = Tint.problem
        }
        missing.font = .preferredFont(forTextStyle: .caption1)
        missing.textColor = .secondaryLabelColor
        makeInsertKeyword(in: insertKeyword) { [weak self] in self?.command.insert($0) }
    }

    func makeView() -> NSView {
        let form = SettingsForm(labelWidth: nil)
        form.row("Name:", name)
        form.row("Command:", Self.line([command.field, insertKeyword]))
        form.row(nil, problem)
        form.row(nil, missing)
        form.row("Applies to:", Self.line([folders, folderNames]))
        form.row(nil, Self.line([files, fileNames]))
        form.row(nil, scopeProblem)
        form.row(
            nil,
            SettingsList.note(
                String(
                    localized:
                        "Shown when every selected item matches; with nothing selected, the folder shown. * is any characters; several patterns are divided by commas."
                ), width: Self.noteWidth))
        form.grid.widthAnchor.constraint(equalToConstant: SettingsList.width).isActive = true
        for field in [name, command.field] {
            field.trailingAnchor.constraint(
                lessThanOrEqualTo: form.grid.trailingAnchor
            ).isActive = true
        }
        name.widthAnchor.constraint(equalTo: command.field.widthAnchor).isActive = true
        for field in [folderNames, fileNames] {
            field.widthAnchor.constraint(equalToConstant: Self.patternWidth).isActive = true
        }
        folders.widthAnchor.constraint(equalTo: files.widthAnchor).isActive = true
        command.field.widthAnchor.constraint(
            equalToConstant: Self.patternWidth + folders.fittingSize.width
        ).isActive = true
        return form.grid
    }

    /// Shows `shown`, keeping the one shown before.
    func edit(_ shown: CustomCommand?, missingPrograms: [String]) {
        showMissing(missingPrograms)
        guard !hasShown || shown?.id != editing else { return }
        hasShown = true
        commit()
        editing = shown?.id
        name.stringValue = shown?.name ?? ""
        text = shown?.command ?? ""
        command.show(text)
        let scope = shown?.scope ?? .anything
        folders.state = scope.folders ? .on : .off
        files.state = scope.files ? .on : .off
        folderNames.stringValue = scope.folderNames
        fileNames.stringValue = scope.fileNames
        for control in [name, command.field, folders, files, folderNames, fileNames] as [NSControl]
        {
            control.isEnabled = shown != nil
        }
        insertKeyword.isEnabled = shown != nil
        showProblems()
    }

    /// Keeps the command typed and the scope.
    func commit() {
        guard let editing else { return }
        settings.customCommands.change(editing, command: text)
        commitScope()
    }

    private func commitScope() {
        guard let editing else { return }
        settings.customCommands.change(editing, scope: scope)
        showProblems()
    }

    private var scope: CommandScope {
        CommandScope(
            folders: folders.state == .on, folderNames: folderNames.stringValue,
            files: files.state == .on, fileNames: fileNames.stringValue)
    }

    private func typed(_ text: String) {
        self.text = text
        showProblems()
    }

    private func showProblems() {
        let found = editing == nil ? nil : CommandText(text).problem
        problem.stringValue = found.map(CommandEditor.text(for:)) ?? ""
        problem.isHidden = found == nil
        let scoped = editing == nil ? nil : scope.problem
        scopeProblem.stringValue = scoped.map(CommandEditor.text(for:)) ?? ""
        scopeProblem.isHidden = scoped == nil
        folderNames.isEnabled = editing != nil && folders.state == .on
        fileNames.isEnabled = editing != nil && files.state == .on
    }

    private func showMissing(_ programs: [String]) {
        missing.stringValue =
            programs.first.map {
                String(
                    localized:
                        "\($0) isn't found on this Mac. The command is left out of the menus.")
            } ?? ""
        missing.isHidden = programs.isEmpty
    }

    /// A name left empty is not taken: the last one given stays. The patterns are kept as
    /// they are typed, the shell not being asked about them.
    func controlTextDidChange(_ notification: Notification) {
        guard let editing else { return }
        if notification.object as? NSTextField === name {
            settings.customCommands.rename(editing, to: name.stringValue)
        } else {
            commitScope()
        }
    }

    private static func line(_ views: [NSView]) -> NSStackView {
        let line = NSStackView(views: views)
        line.spacing = spacing
        line.alignment = .firstBaseline
        return line
    }
}
