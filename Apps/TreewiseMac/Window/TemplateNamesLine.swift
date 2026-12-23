import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The line below a template's tree in Settings' Templates tab that says which name settings
/// the selected folder gives the folders made from it (ADR 0101), with Edit… and Remove, or
/// Add Name Pattern… for a folder without a pattern. Editing opens the field of the saved
/// patterns with a menu of those, and says which folders change along (ADR 0198).
@MainActor
final class TemplateNamesLine: NSObject {
    private static let spacing: CGFloat = 6

    private let label = NSTextField(wrappingLabelWithString: "")
    private lazy var edit = small(
        String(localized: "Edit…"), "editTemplatePattern",
        run: { [weak self] in self?.startEditing() })
    private lazy var remove = small(
        String(localized: "Remove"), "removeTemplateNameSettings",
        run: { [weak self] in self?.onRemove() })
    private lazy var cancel = small(
        String(localized: "Cancel"), "cancelTemplatePattern",
        run: { [weak self] in self?.stopEditing() })
    private lazy var save = small(
        String(localized: "Save"), "saveTemplatePattern",
        run: { [weak self] in self?.commit() })
    private let pattern = PatternFieldDriver(text: "")
    private let saved = SavedPatternsMenu()
    private let problem = NSTextField(labelWithString: "")
    private let reach = NSTextField(wrappingLabelWithString: "")
    private let line = NSStackView()
    private let editor = NSStackView()
    private var names: FolderNameSettings?
    private var text = ""
    private var addOns: [CompletionKeywords.AddOnFields] = []
    private var offAddOns: [CompletionKeywords.AddOnFields] = []

    private lazy var insert = InsertFieldButton(
        keywords: { [weak self] in self?.keywords ?? [] },
        insert: { [weak self] in self?.pattern.insert($0) })
    private var keywords: [CompletionKeyword] {
        CompletionKeywords.savedPattern(addOns: addOns, offAddOns: offAddOns, on: .today)
    }

    /// Called when Remove is clicked.
    var onRemove: () -> Void = {}
    /// Called with the pattern to keep for the folder.
    var onSave: (String) -> Void = { _ in }
    /// Says which folders follow the folder shown.
    var readReach: () async -> String = { "" }

    /// The line's view, with the editor in its place while a pattern is edited.
    private(set) lazy var view: NSView = {
        label.textColor = .secondaryLabelColor
        label.font = TextStyle.small
        label.setAccessibilityIdentifier("templateNameSettings")
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        line.setViews([label], in: .leading)
        line.setViews([edit, remove], in: .trailing)
        line.alignment = .firstBaseline
        makeEditor()
        let stack = NSStackView(views: [line, editor])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.isHidden = true
        for part in [line, editor] {
            part.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        editor.isHidden = true
        return stack
    }()

    private func small(_ title: String, _ identifier: String, run: @escaping @MainActor () -> Void)
        -> ClosureButton
    {
        let button = ClosureButton(title: title, run: run)
        button.controlSize = .small
        button.setAccessibilityIdentifier(identifier)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private func makeEditor() {
        pattern.field.setAccessibilityLabel(String(localized: "Pattern"))
        pattern.field.setAccessibilityIdentifier("templatePatternField")
        pattern.onChange = { [weak self] in self?.typed($0) }
        pattern.onSubmit = { [weak self] in self?.commit() }
        pattern.completes { [weak self] in self?.keywords ?? [] }
        connectSavedPatterns()
        for note in [problem, reach] {
            note.font = TextStyle.small
            note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        problem.textColor = Tint.problem
        reach.textColor = .secondaryLabelColor
        reach.setAccessibilityIdentifier("templatePatternReach")
        let field = NSStackView(views: [
            NSTextField(labelWithString: String(localized: "Pattern:")), pattern.field, insert,
            saved,
        ])
        let buttons = NSStackView()
        buttons.setViews([reach], in: .leading)
        buttons.setViews([cancel, save], in: .trailing)
        editor.setViews([field, problem, buttons], in: .top)
        editor.orientation = .vertical
        editor.alignment = .leading
        editor.spacing = Self.spacing
        for part in [field, buttons] {
            part.widthAnchor.constraint(equalTo: editor.widthAnchor).isActive = true
        }
    }

    /// The template gets a copy of the text of the saved pattern chosen.
    private func connectSavedPatterns() {
        saved.choices = { [weak self] in
            AppServices.settings.savedPatterns.patterns.map {
                SavedPatternChoice(
                    pattern: $0, problem: nil, isCurrent: $0.text == self?.text)
            }
        }
        saved.onlyChooses = true
        saved.use = { [weak self] id in
            guard let self,
                let chosen = AppServices.settings.savedPatterns.patterns.first(where: {
                    $0.id == id
                })
            else { return }
            pattern.replace(with: chosen.text)
            typed(chosen.text)
        }
    }

    /// Shows the name settings of the folder selected, named `folder`; hides the line when
    /// none is. Another folder ends the editing.
    func show(_ names: FolderNameSettings?, folder: String?) {
        stopEditing()
        self.names = names
        view.isHidden = folder == nil
        guard let folder else { return }
        let text =
            names.map { Self.text(for: $0, addOnNames: FolderTemplatesService.addOnNames) }
            ?? String(localized: "“\(folder)” gives no name pattern.")
        label.attributedStringValue = Self.coloured(text, pattern: names?.pattern)
        edit.title =
            names?.pattern == nil
            ? String(localized: "Add Name Pattern…") : String(localized: "Edit…")
        remove.isHidden = names == nil
    }

    /// Opens the pattern field with the folder's pattern.
    func startEditing() {
        line.isHidden = true
        editor.isHidden = false
        pattern.replace(with: names?.pattern ?? "")
        typed(names?.pattern ?? "")
        problem.isHidden = true
        reach.stringValue = ""
        view.window?.makeFirstResponder(pattern.field)
        Task { [weak self] in
            guard let text = await self?.readReach() else { return }
            self?.reach.stringValue = text
        }
        Task { [weak self] in
            let settings = AppServices.settings
            let split = await CompletionKeywords.addOns(
                from: AppServices.moduleHost,
                licence: LaunchOptions.licenceKeeper(for: settings).context(),
                preferences: settings.addOns)
            self?.addOns = split.on
            self?.offAddOns = split.off
        }
    }

    private func stopEditing() {
        line.isHidden = false
        editor.isHidden = true
    }

    private func typed(_ text: String) {
        self.text = text.trimmingCharacters(in: .whitespaces)
        let found = NameTemplate.problemInForm(of: self.text)
        problem.stringValue = found.map(NameReviewText.text(for:)) ?? ""
        problem.isHidden = found == nil || self.text.isEmpty
        save.isEnabled = found == nil && !self.text.isEmpty
    }

    private func commit() {
        guard save.isEnabled else { return }
        let kept = text
        stopEditing()
        onSave(kept)
    }

    /// Grey text with the pattern in it as every pattern shows, its fields in their colours.
    private static func coloured(_ text: String, pattern: String?) -> NSAttributedString {
        let line = NSMutableAttributedString(
            string: text,
            attributes: [.font: TextStyle.small, .foregroundColor: NSColor.secondaryLabelColor])
        if let pattern, let place = text.range(of: pattern) {
            let shown = NSMutableAttributedString(attributedString: PatternText.coloured(pattern))
            shown.addAttribute(
                .foregroundColor, value: NSColor.labelColor,
                range: NSRange(location: 0, length: shown.length))
            line.replaceCharacters(in: NSRange(place, in: text), with: shown)
        }
        return line
    }

    /// `Names: Advanced File Name Patterns “{year} Invoice {seq}”`: each add-on that is on, in
    /// its order, with its pattern when it has one of its own.
    static func text(for names: FolderNameSettings, addOnNames: [String: String]) -> String {
        let addOns = names.enabledModules.map { id in
            let name = addOnNames[id] ?? id
            guard let pattern = names.patterns[id] else { return name }
            return "\(name) “\(pattern)”"
        }
        return String(localized: "Names: \(addOns.formatted(.list(type: .and)))")
    }
}
