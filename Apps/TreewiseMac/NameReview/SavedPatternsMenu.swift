import AppKit
import TreewiseCore
import TreewiseUI

/// Patterns, the menu beside an add-on's pattern: first the patterns the add-on found in
/// the files selected as examples, each with how many of them fit it (ADR 0175), and in
/// this folder, each with how many names fit it (ADR 0067), then the saved patterns by name
/// (ADR 0068), each with its text in the colours of its fields and the current one checked;
/// a saved one the add-on cannot use is dimmed, with the reason as its tooltip. Then Save
/// Pattern… and Edit Saved Patterns…; when the folder changed a pattern picked from a saved
/// one, Update "name" and Save as New Pattern… in place of Save Pattern…. The menu is built
/// each time it opens, so it shows the add-on as it is then.
@MainActor
final class SavedPatternsMenu: NSButton {
    /// The space between the button and the menu below it.
    private static let menuGap: CGFloat = 4
    /// The space between a pattern's name and its text.
    private static let separator = "   "

    var choices: () -> [SavedPatternChoice] = { [] }
    var found: () -> (candidates: [PatternCandidate], current: String) = { ([], "") }
    var examples: () -> [PatternCandidate] = { [] }
    var use: (SavedPattern.ID) -> Void = { _ in }
    var useFound: (String) -> Void = { _ in }
    /// The pattern of the folder's template to go back to, and the template the pattern can
    /// be saved to (ADR 0198).
    var template: () -> (pattern: TemplatePattern?, saveTo: String?) = { (nil, nil) }
    var useTemplate: () -> Void = {}
    var saveToTemplate: () -> Void = {}
    /// Whether going back to the add-on's own pattern recognizes it in the folder again.
    var recognizes: () -> Bool = { true }
    /// Goes back to the add-on's own pattern; nil where the menu has no such pattern.
    var reset: (() -> Void)?
    var toUpdate: () -> String? = { nil }
    var update: () -> Void = {}
    var save: () -> Void = {}
    /// Whether there is a pattern to save: not while the one typed cannot be used.
    var canSave: () -> Bool = { true }
    var edit: () -> Void = {}
    /// Whether the menu offers saved patterns to choose and nothing else.
    var onlyChooses = false

    /// Patterns, a small button that opens the menu below it, as a pull-down does.
    init() {
        super.init(frame: .zero)
        title = String(localized: "Patterns")
        bezelStyle = .push
        // The chevron would name the button otherwise.
        setAccessibilityLabel(title)
        controlSize = .small
        font = TextStyle.small
        image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        // At this scale the title keeps the line of the button beside it.
        symbolConfiguration = NSImage.SymbolConfiguration(scale: .small)
        imagePosition = .imageTrailing
        target = self
        action = #selector(showMenu)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func showMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let hasTemplate = addTemplateItems(to: menu)
        let (candidates, current) = found()
        let groups = [
            (String(localized: "Found in the Selected Files"), examples()),
            (String(localized: "Found in This Folder"), candidates),
        ].filter { !$0.1.isEmpty }
        for (title, patterns) in groups {
            menu.addItem(.sectionHeader(title: title))
            for candidate in patterns {
                menu.addItem(item(for: candidate, isCurrent: candidate.text == current))
            }
        }
        if hasTemplate || !groups.isEmpty {
            menu.addItem(.sectionHeader(title: String(localized: "Saved")))
        }
        for choice in choices() { menu.addItem(item(for: choice)) }
        if !onlyChooses { addSavingItems(to: menu) }
        let below = isFlipped ? bounds.maxY + Self.menuGap : bounds.minY - Self.menuGap
        menu.popUp(positioning: nil, at: CGPoint(x: bounds.minX, y: below), in: self)
    }

    private func addSavingItems(to menu: NSMenu) {
        menu.addItem(.separator())
        if reset != nil {
            menu.addItem(
                action(recognizes() ? "Recognize Again" : "Use Default", #selector(resetChosen)))
        }
        if let name = toUpdate() {
            menu.addItem(action("Update “\(name)”", #selector(updateChosen)))
            menu.addItem(action("Save as New Pattern…", #selector(saveChosen)))
        } else {
            let item = action("Save Pattern…", #selector(saveChosen))
            item.isEnabled = canSave()
            menu.addItem(item)
        }
        menu.addItem(action("Edit Saved Patterns…", #selector(editChosen)))
    }

    /// Use Template's Pattern and Save to Template, under the template's name; false when the
    /// folder has neither.
    private func addTemplateItems(to menu: NSMenu) -> Bool {
        let (pattern, saveTo) = template()
        guard let name = pattern?.templateName ?? saveTo else { return false }
        menu.addItem(.sectionHeader(title: String(localized: "Template “\(name)”")))
        if let pattern {
            let item = action("Use Template’s Pattern", #selector(useTemplateChosen))
            let title = NSMutableAttributedString(
                string: item.title + Self.separator, attributes: [.font: NSFont.menuFont(ofSize: 0)]
            )
            title.append(Self.coloured(pattern.text))
            item.attributedTitle = title
            menu.addItem(item)
        }
        if saveTo != nil {
            menu.addItem(action("Save to Template", #selector(saveToTemplateChosen)))
        }
        return true
    }

    @objc private func useTemplateChosen() { useTemplate() }

    @objc private func saveToTemplateChosen() { saveToTemplate() }

    /// A pattern found in the folder, in the colours of its fields, with how many of the
    /// folder's names fit it.
    private func item(for candidate: PatternCandidate, isCurrent: Bool) -> NSMenuItem {
        let item = NSMenuItem(
            title: candidate.text, action: #selector(useFoundChosen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = candidate.text
        item.state = isCurrent ? .on : .off
        let title = NSMutableAttributedString(attributedString: Self.coloured(candidate.text))
        title.append(
            NSAttributedString(
                string: Self.separator
                    + String(localized: "\(candidate.fits) of \(candidate.of) names"),
                attributes: [
                    .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]))
        item.attributedTitle = title
        return item
    }

    /// A pattern's text, with each field in its colour.
    private static func coloured(_ pattern: String) -> NSAttributedString {
        let text = NSMutableAttributedString(
            string: pattern,
            attributes: [
                .font: TextStyle.pattern
            ])
        for mark in FieldColors.marks(inPattern: pattern) {
            text.addAttribute(.backgroundColor, value: mark.color, range: mark.range)
        }
        return text
    }

    @objc private func useFoundChosen(_ item: NSMenuItem) {
        if let text = item.representedObject as? String { useFound(text) }
    }

    private func item(for choice: SavedPatternChoice) -> NSMenuItem {
        let item = NSMenuItem(
            title: choice.pattern.name, action: #selector(useChosen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = choice.pattern.id
        item.state = choice.isCurrent ? .on : .off
        item.isEnabled = choice.problem == nil
        let title = NSMutableAttributedString(
            string: choice.pattern.name + Self.separator,
            attributes: [.font: NSFont.menuFont(ofSize: 0)])
        let text = NSMutableAttributedString(
            string: choice.pattern.text,
            attributes: [
                .font: TextStyle.pattern,
                .foregroundColor: NSColor.secondaryLabelColor,
            ])
        for mark in FieldColors.marks(inPattern: choice.pattern.text) {
            text.addAttribute(
                .backgroundColor, value: mark.color, range: mark.range)
        }
        title.append(text)
        item.attributedTitle = title
        if let problem = choice.problem { item.toolTip = NameReviewText.text(for: problem) }
        return item
    }

    private func action(_ title: String.LocalizationValue, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(
            title: String(localized: title), action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func useChosen(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { use(id) }
    }

    @objc private func resetChosen() { reset?() }

    @objc private func saveChosen() { save() }

    @objc private func updateChosen() { update() }

    @objc private func editChosen() { edit() }
}
