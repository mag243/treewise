import AppKit
import TreewiseUI

/// A file's new name, taken when the user leaves the field, so the list does not change
/// while they type. Until the user clicks in, the parts the pattern's fields filled in show
/// in their colours, as Suggest Names shows them; while the name is typed in it is plain
/// (ADR 0188).
@MainActor
final class SmartFilingNameField: NSTextField, NSTextFieldDelegate {
    private let given: String
    private let marks: [ColoredRange]
    private let commit: @MainActor (String) -> Void

    init(
        _ name: String, marks: [SmartFilingNaming.Mark], color: NSColor,
        commit: @escaping @MainActor (String) -> Void
    ) {
        given = name
        self.marks = marks.map { ColoredRange(range: $0.range, colorIndex: $0.colorIndex) }
        self.commit = commit
        super.init(frame: .zero)
        font = .systemFont(ofSize: NSFont.systemFontSize)
        textColor = color
        isEditable = true
        isBezeled = true
        bezelStyle = .roundedBezel
        usesSingleLineMode = true
        cell?.isScrollable = true
        delegate = self
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        showMarked()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func becomeFirstResponder() -> Bool {
        // Plain text to type in: the colours belong to the name as the pattern made it.
        attributedStringValue = NSAttributedString(string: stringValue, attributes: plain)
        return super.becomeFirstResponder()
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if stringValue != given { return commit(stringValue) }
        showMarked()
    }

    /// The field's font and colour.
    private var plain: [NSAttributedString.Key: Any] {
        [
            .font: font ?? .systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: textColor ?? .labelColor,
        ]
    }

    /// The name with its parts in their colours, in the field's own colour.
    private func showMarked() {
        let text = NSMutableAttributedString(string: given, attributes: plain)
        let length = (given as NSString).length
        for mark in marks where NSMaxRange(mark.range) <= length {
            text.addAttribute(.backgroundColor, value: mark.color, range: mark.range)
        }
        attributedStringValue = text
    }
}

/// A small button that chooses a folder: one that opens a menu of folders, with a chevron;
/// one that asks for a folder, with an ellipsis; or a file's own, with a folder's symbol
/// alone.
@MainActor
final class SmartFilingChoiceButton: NSButton {
    var run: @MainActor () -> Void = {}

    init() {
        super.init(frame: .zero)
        bezelStyle = .push
        controlSize = .small
        symbolConfiguration = NSImage.SymbolConfiguration(scale: .small)
        target = self
        action = #selector(clicked)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows Other, which opens the menu.
    func showOther() { show(String(localized: "Other"), isMenu: true) }

    /// Shows Choose Folder, for a file that has none yet.
    func showChooseFolder(isMenu: Bool) {
        show(
            isMenu ? String(localized: "Choose Folder") : String(localized: "Choose Folder…"),
            isMenu: isMenu)
    }

    private func show(_ title: String, isMenu: Bool) {
        self.title = title
        image =
            isMenu
            ? NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil) : nil
        imagePosition = isMenu ? .imageTrailing : .noImage
        setAccessibilityLabel(title)
    }

    /// Shows a folder alone, for the button of one file, which names it for VoiceOver.
    func showFolder(for name: String) {
        title = ""
        image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        imagePosition = .imageOnly
        let label = String(localized: "Other Folder for \(name)")
        setAccessibilityLabel(label)
        toolTip = String(localized: "Send this file to another folder")
    }

    @objc private func clicked() { run() }
}
