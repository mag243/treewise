import AppKit
import TreewiseCore
import TreewiseUI

/// The name, the command and the scope of the command chosen in Settings › Commands
/// (ADR 0155): the command with its keywords in their colours and Insert Keyword, Applies to
/// with its two lines, and what is wrong with either. The command is kept when the user
/// commits it, with Return, by leaving the field or the command, so a half-typed program is
/// not looked for; the name and the patterns are kept as they are typed, which asks the
/// shell nothing (`CommandAvailability`). A command whose text came from outside this Mac
/// says so, with what this Mac knew, Approve, and Restore Previous or Remove Command; a text that sync changes while it is
/// shown replaces the one shown unless the user typed in it. With no command chosen,
/// everything is off.
@MainActor
final class CommandEditor: NSObject, NSTextFieldDelegate {
    private static let patternWidth: CGFloat = 260
    private static let noteWidth: CGFloat = 380
    private static let spacing: CGFloat = 8

    private let settings: BrowserSettings
    private let name = NSTextField(string: "")
    private let command = PatternFieldDriver(text: "", marks: CommandEditor.marks(in:))
    private let insertKeyword = NSPopUpButton(frame: .zero, pullsDown: true)
    private let nameProblem = NSTextField(
        labelWithString: String(localized: "Another command has this name."))
    private let problem = NSTextField(labelWithString: "")
    private let missing = NSTextField(labelWithString: "")
    private let outside = NSTextField(labelWithString: "")
    private lazy var approve = SettingsForm.button("Approve") { [weak self] in
        self?.approveShown()
    }
    private lazy var settle = SettingsForm.button("Restore Previous") { [weak self] in
        self?.settleShown()
    }
    private var standing: ApprovedCommands.Standing = .approved
    /// The form, whose rows under the command hide with what they say, so no gap stays.
    private weak var grid: NSGridView?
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
    /// The command's text as last shown or kept, to tell what the user typed from it.
    private var kept = ""

    init(settings: BrowserSettings) {
        self.settings = settings
        super.init()
        name.setAccessibilityLabel(String(localized: "Name"))
        name.delegate = self
        command.field.setAccessibilityLabel(String(localized: "Command"))
        command.onChange = { [weak self] in self?.typed($0) }
        command.completes({ CompletionKeywords.command(on: .today) }, isShell: true)
        command.onSubmit = { [weak self] in self?.commit() }
        command.onEndEditing = { [weak self] in self?.commit() }
        for field in [folderNames, fileNames] {
            field.delegate = self
            field.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        }
        folderNames.setAccessibilityLabel(String(localized: "Folder names"))
        fileNames.setAccessibilityLabel(String(localized: "File names"))
        for label in [nameProblem, problem, scopeProblem] {
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = Tint.problem
        }
        for label in [missing, outside] {
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = .secondaryLabelColor
        }
        outside.lineBreakMode = .byTruncatingMiddle
        outside.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for button in [approve, settle] { button.controlSize = .small }
        makeInsertKeyword(in: insertKeyword) { [weak self] in self?.command.insert($0) }
    }

    func makeView() -> NSView {
        let form = SettingsForm(labelWidth: nil)
        form.row("Name:", name)
        form.row(nil, nameProblem)
        form.row("Command:", Self.line([command.field, insertKeyword]))
        form.row(nil, problem)
        form.row(nil, missing)
        form.row(nil, Self.line([outside, approve, settle]))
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
        grid = form.grid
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

    /// Shows `shown`, keeping the one shown before; `standing` says whether its text came
    /// from outside this Mac.
    func edit(
        _ shown: CustomCommand?, missingPrograms: [String], standing: ApprovedCommands.Standing
    ) {
        showMissing(missingPrograms)
        showOutside(standing)
        guard !hasShown || shown?.id != editing else {
            showChanged(shown)
            return
        }
        hasShown = true
        commit()
        editing = shown?.id
        name.stringValue = shown?.name ?? ""
        show(nameProblem, false)
        text = shown?.command ?? ""
        kept = text
        command.replace(with: text)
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
        if text != kept {
            settings.customCommands.change(editing, command: text)
            kept = text
        }
        commitScope()
    }

    /// Shows the text of `shown` that changed since it was shown, as through sync, unless
    /// the user typed in it.
    private func showChanged(_ shown: CustomCommand?) {
        guard let shown, shown.command != kept, text == kept else { return }
        text = shown.command
        kept = text
        command.replace(with: text)
        showProblems()
    }

    private func showOutside(_ standing: ApprovedCommands.Standing) {
        self.standing = standing
        show(outside.superview, standing != .approved)
        switch standing {
        case .changed(let previous):
            outside.stringValue = String(
                localized: "Changed outside this Mac. This Mac knew: \(previous)")
            settle.title = String(localized: "Restore Previous")
        case .new, .approved:
            outside.stringValue = String(
                localized: "Added outside this Mac. Treewise asks before it runs.")
            settle.title = String(localized: "Remove Command")
        }
    }

    private func approveShown() {
        guard let editing,
            let shown = settings.customCommands.commands.first(where: { $0.id == editing })
        else { return }
        settings.approve(shown)
    }

    private func settleShown() {
        guard let editing,
            let shown = settings.customCommands.commands.first(where: { $0.id == editing })
        else { return }
        CommandApproval.settle(shown, standing: standing, settings: settings)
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
        show(problem, found != nil)
        let scoped = editing == nil ? nil : scope.problem
        scopeProblem.stringValue = scoped.map(CommandEditor.text(for:)) ?? ""
        show(scopeProblem, scoped != nil)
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
        show(missing, !programs.isEmpty)
    }

    /// A name left empty, or one another command has, is not taken: the last one given
    /// stays, and a taken name says so while it stands in the field. The patterns are kept
    /// as they are typed, the shell not being asked about them.
    func controlTextDidChange(_ notification: Notification) {
        guard let editing else { return }
        if notification.object as? NSTextField === name {
            let refused = settings.customCommands.rename(editing, to: name.stringValue)
            show(nameProblem, refused == .nameTaken)
        } else {
            commitScope()
        }
    }

    /// A name that was not taken makes way for the command's own when the field is left.
    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === name, let editing,
            let kept = settings.customCommands.commands.first(where: { $0.id == editing })
        else { return }
        name.stringValue = kept.name
        show(nameProblem, false)
    }

    /// Shows or hides `view` with its row of the form.
    private func show(_ view: NSView?, _ isShown: Bool) {
        guard let view else { return }
        view.isHidden = !isShown
        grid?.cell(for: view)?.row?.isHidden = !isShown
    }

    private static func line(_ views: [NSView]) -> NSStackView {
        let line = NSStackView(views: views)
        line.spacing = spacing
        line.alignment = .firstBaseline
        return line
    }
}
