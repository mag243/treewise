import AppKit
import TreewiseCore
import TreewiseUI

/// The name and the pattern of the selected saved pattern. A pattern is kept when the user
/// commits it, with Return, by leaving the field or by leaving the pattern, not with each
/// key, as each change of the text is a version that folders are offered (ADR 0068). Only
/// what was typed is kept: the pattern can also change elsewhere, as with Update in the
/// overview of names, and then the fields follow.
@MainActor
final class SavedPatternEditor: NSObject, NSTextFieldDelegate {
    let settings: BrowserSettings
    private let name = NSTextField(string: "")
    private let pattern = PatternFieldDriver(text: "")
    private let problem = NSTextField(labelWithString: "")
    private var editing: SavedPattern.ID?
    private var text = ""
    /// The text of the pattern as the list had it when the field last showed or kept it.
    private var saved = ""
    /// Whether the field holds something else than the list gave it.
    private var isTyped: Bool { text.trimmingCharacters(in: .whitespaces) != saved }
    /// The add-ons for names and their fields, which a saved pattern's keywords come from,
    /// and those that are off, whose fields come last, folded (ADR 0159).
    private var addOns: [CompletionKeywords.AddOnFields] = []
    private var offAddOns: [CompletionKeywords.AddOnFields] = []

    private lazy var insert = InsertFieldButton(
        keywords: { [weak self] in self?.keywords ?? [] },
        insert: { [weak self] in self?.pattern.insert($0) })
    private var keywords: [CompletionKeyword] {
        CompletionKeywords.savedPattern(addOns: addOns, offAddOns: offAddOns, on: .today)
    }

    /// Reads again which add-ons work and are on, as after a key entered in the Add-ons tab.
    func refreshAddOns() {
        Task { [weak self, settings] in
            let split = await CompletionKeywords.addOns(
                from: AppServices.moduleHost,
                licence: LaunchOptions.licenceKeeper(for: settings).context(),
                preferences: settings.addOns)
            self?.addOns = split.on
            self?.offAddOns = split.off
        }
    }

    init(settings: BrowserSettings) {
        self.settings = settings
        super.init()
        pattern.completes { [weak self] in self?.keywords ?? [] }
        refreshAddOns()
        name.placeholderString = String(localized: "Name")
        name.setAccessibilityLabel(String(localized: "Name"))
        name.delegate = self
        pattern.field.setAccessibilityLabel(String(localized: "Pattern"))
        pattern.onChange = { [weak self] in self?.typed($0) }
        pattern.onSubmit = { [weak self] in self?.commit() }
        pattern.onEndEditing = { [weak self] in self?.commit() }
        problem.font = TextStyle.small
        problem.textColor = Tint.problem
    }

    func makeView() -> NSView {
        let form = SettingsForm(labelWidth: nil)
        form.row("Name:", name)
        let line = NSStackView(views: [pattern.field, insert])
        form.row("Pattern:", line)
        form.row(nil, problem)
        // The fields end where the list above them ends.
        form.grid.widthAnchor.constraint(equalToConstant: SettingsList.width).isActive = true
        for field in [name, line] {
            field.trailingAnchor.constraint(equalTo: form.grid.trailingAnchor).isActive = true
        }
        form.grid.column(at: 0).xPlacement = .trailing
        return form.grid
    }

    /// Shows `chosen`, keeping what was typed for the one shown before when that can be read.
    func edit(_ chosen: SavedPattern?) {
        if chosen?.id == editing {
            follow(chosen)
        } else {
            commit()
            editing = chosen?.id
            name.stringValue = chosen?.name ?? ""
            show(chosen?.text ?? "")
        }
    }

    /// Shows what changed elsewhere in the pattern being edited, unless the user is typing.
    private func follow(_ chosen: SavedPattern?) {
        guard let chosen else { return }
        if name.currentEditor() == nil, name.stringValue != chosen.name {
            name.stringValue = chosen.name
        }
        if chosen.text != saved, !isTyped { show(chosen.text) }
    }

    private func show(_ text: String) {
        self.text = text
        saved = text
        pattern.replace(with: text)
        showProblem()
    }

    /// Keeps the typed pattern when it can be read; one not typed in changes nothing.
    func commit() {
        guard let editing, isTyped, NameTemplate.problemInForm(of: text) == nil else { return }
        saved = text.trimmingCharacters(in: .whitespaces)
        settings.savedPatterns.change(editing, to: text)
    }

    private func typed(_ text: String) {
        self.text = text
        showProblem()
    }

    private func showProblem() {
        let found = NameTemplate.problemInForm(of: text)
        problem.stringValue = found.map(NameReviewText.text(for:)) ?? ""
        problem.isHidden = found == nil
    }

    /// An empty name is not taken: the last one given stays.
    func controlTextDidChange(_ notification: Notification) {
        guard let editing else { return }
        settings.savedPatterns.rename(editing, to: name.stringValue)
    }
}
