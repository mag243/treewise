import AppKit
import TreewiseCore
import TreewiseUI

/// One row of the overview of files to file: the head of a group, or a file in it.
enum SmartFilingReviewRow: Equatable {
    /// Files that each belong in one of a few folders.
    case severalHead
    /// A folder and the files that go there.
    case folderHead(SmartFilingDestination, [SmartFilingReviewModel.Entry])
    /// Files that stay where they are.
    case unknownHead
    /// A file with a folder, its name there to be changed.
    case file(SmartFilingReviewModel.Entry)
    /// A file without a folder, with a button to choose one.
    case open(SmartFilingReviewModel.Entry)

    /// What the row is about, whatever of it changed.
    enum Identity: Equatable {
        case severalHead, unknownHead
        case folder(FileItem.ID)
        case file(FileItem.ID)
        case open(FileItem.ID)
    }

    var identity: Identity {
        switch self {
        case .severalHead: .severalHead
        case .unknownHead: .unknownHead
        case .folderHead(let destination, _): .folder(destination.folder)
        case .file(let entry): .file(entry.id)
        case .open(let entry): .open(entry.id)
        }
    }

    @MainActor
    static func rows(of model: SmartFilingReviewModel) -> [SmartFilingReviewRow] {
        model.groups.flatMap { group -> [SmartFilingReviewRow] in
            switch group {
            case .several(let entries): [.severalHead] + entries.map(Self.open)
            case .folder(let folder, let entries):
                [.folderHead(folder, entries)] + entries.map(Self.file)
            case .unknown(let entries): [.unknownHead] + entries.map(Self.open)
            }
        }
    }
}

// MARK: - The views

@MainActor
extension SmartFilingReviewRow {
    private static let inset: CGFloat = 8
    private static let headInset: CGFloat = 10
    private static let spacing: CGFloat = 8
    private static let nameWidth: CGFloat = 220
    /// How far a problem's line starts inside its name field, where the field's text starts.
    private static let problemIndent: CGFloat = 4

    func makeView(for sheet: SmartFilingReviewController) -> NSView {
        switch self {
        case .severalHead:
            return Self.head(
                String(localized: "Choose a folder for these files"))
        case .unknownHead:
            return Self.head(
                String(localized: "Treewise does not know – these stay where they are"))
        case .folderHead(let destination, let entries):
            return Self.folderHead(destination, entries, for: sheet)
        case .file(let entry): return Self.file(entry, for: sheet)
        case .open(let entry): return Self.open(entry, for: sheet)
        }
    }

    private static func head(_ title: String) -> NSView {
        row([SettingsList.subheading(title)], top: headInset)
    }

    private static func folderHead(
        _ destination: SmartFilingDestination, _ entries: [SmartFilingReviewModel.Entry],
        for sheet: SmartFilingReviewController
    ) -> NSView {
        let path = NSTextField(labelWithString: SmartFilingText.path(destination))
        path.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        // The end of a path says most.
        path.lineBreakMode = .byTruncatingHead
        path.toolTip = path.stringValue
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let about =
            destination.isNew
            ? String(localized: "new folder")
            : entries.count == 1
                ? SmartFilingText.reason(destination, sender: entries[0].proposal.sender)
                : String(localized: "\(entries.count) files")
        let note = NSTextField(labelWithString: about ?? "")
        note.font = .preferredFont(forTextStyle: .caption1)
        note.textColor = .secondaryLabelColor
        note.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        return row(
            [
                path, note, spacer(),
                other(String(localized: "Other"), for: entries, isMenu: true, sheet: sheet),
            ], top: headInset)
    }

    private static func file(
        _ entry: SmartFilingReviewModel.Entry, for sheet: SmartFilingReviewController
    ) -> NSView {
        let shown = ProposedName.shownName(fromDisk: entry.item.name)
        let model = sheet.model
        let include = ClosureCheckbox(title: "") { model.setIncluded($0, for: entry.id) }
        include.state = entry.isIncluded ? .on : .off
        include.setAccessibilityLabel(String(localized: "File \(shown)"))
        let name = label(shown)
        name.widthAnchor.constraint(equalToConstant: nameWidth).isActive = true
        let arrow = NSTextField(labelWithString: "→")
        arrow.textColor = .secondaryLabelColor
        arrow.setAccessibilityElement(false)
        let field = SmartFilingNameField(entry.name) { model.setName($0, of: entry.id) }
        field.isEnabled = entry.isIncluded
        field.textColor = entry.hasInvalidName || entry.clashes ? Tint.problem : .labelColor
        field.toolTip = problem(of: entry)
        field.setAccessibilityLabel(String(localized: "New name of \(shown)"))
        let line = row([include, name, arrow, field])
        guard let problem = problem(of: entry) else { return line }
        return withProblem(problem, below: line, under: field)
    }

    /// `line` with `problem` below its name field, in the colour of the name, so it reads
    /// without the pointer on the field.
    private static func withProblem(_ problem: String, below line: NSView, under field: NSView)
        -> NSView
    {
        let text = NSTextField(wrappingLabelWithString: problem)
        text.font = .preferredFont(forTextStyle: .caption1)
        text.textColor = Tint.problem
        text.setAccessibilityIdentifier("smartFilingReviewProblem")
        let view = NSView()
        for part in [line, text] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: view.topAnchor),
            line.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            text.topAnchor.constraint(equalTo: line.bottomAnchor, constant: -inset / 2),
            text.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: problemIndent),
            text.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            text.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset / 2),
        ])
        return view
    }

    /// Why a name cannot be filed: it cannot be used, or a file above wants it too, the
    /// line Suggest Names shows for that (ADR 0064).
    private static func problem(of entry: SmartFilingReviewModel.Entry) -> String? {
        if entry.hasInvalidName { return String(localized: "This name cannot be used") }
        return entry.clashes ? NameReviewText.text(for: .duplicateInBatch) : nil
    }

    private static func open(
        _ entry: SmartFilingReviewModel.Entry, for sheet: SmartFilingReviewController
    ) -> NSView {
        let name = label(ProposedName.shownName(fromDisk: entry.item.name))
        let destinations = entry.proposal.several
        let about = NSTextField(
            labelWithString: SmartFilingText.briefNames(destinations).joined(separator: " · "))
        about.textColor = .secondaryLabelColor
        about.lineBreakMode = .byTruncatingTail
        about.toolTip = destinations.map(SmartFilingText.path).joined(separator: "\n")
        about.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        let isMenu = !entry.proposal.destinations.isEmpty
        let title = String(localized: "Choose Folder")
        return row([
            name, about, spacer(), other(title, for: [entry], isMenu: isMenu, sheet: sheet),
        ])
    }

    private static func other(
        _ title: String, for entries: [SmartFilingReviewModel.Entry], isMenu: Bool,
        sheet: SmartFilingReviewController
    ) -> NSView {
        let button = SmartFilingChoiceButton()
        button.show(title, isMenu: isMenu)
        button.run = { [weak sheet, weak button] in
            if let button { sheet?.chooseOther(for: entries, under: button) }
        }
        return button
    }

    private static func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        // The start and the extension of a file's name say most.
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = text
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    private static func spacer() -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        return spacer
    }

    private static func row(_ views: [NSView], top: CGFloat = inset / 2) -> NSView {
        let row = NSStackView(views: views)
        row.spacing = spacing
        row.edgeInsets = NSEdgeInsets(
            top: top, left: inset, bottom: inset / 2, right: inset)
        return row
    }
}

/// A file's new name, taken when the user leaves the field, so the list does not change
/// while they type.
@MainActor
private final class SmartFilingNameField: NSTextField, NSTextFieldDelegate {
    private let given: String
    private let commit: @MainActor (String) -> Void

    init(_ name: String, commit: @escaping @MainActor (String) -> Void) {
        given = name
        self.commit = commit
        super.init(frame: .zero)
        stringValue = name
        isEditable = true
        isBezeled = true
        bezelStyle = .roundedBezel
        usesSingleLineMode = true
        cell?.isScrollable = true
        delegate = self
        setContentHuggingPriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func controlTextDidEndEditing(_ notification: Notification) {
        if stringValue != given { commit(stringValue) }
    }
}

/// A small button that opens a menu of folders, with AppKit's arrow, or asks for a folder,
/// with an ellipsis.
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

    func show(_ title: String, isMenu: Bool) {
        self.title = isMenu ? title : title + "…"
        image =
            isMenu
            ? NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil) : nil
        imagePosition = isMenu ? .imageTrailing : .noImage
        setAccessibilityLabel(self.title)
    }

    @objc private func clicked() { run() }
}
