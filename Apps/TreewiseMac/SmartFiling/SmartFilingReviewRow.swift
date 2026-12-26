import AppKit
import TreewiseCore
import TreewiseUI

/// One row of the overview of files to file: the head of a group, or a file in it.
enum SmartFilingReviewRow: Equatable {
    /// Files that each belong in one of a few folders.
    case severalHead
    /// A folder, the files that go there, and the pattern they are named by, or why there is
    /// none.
    case folderHead(
        SmartFilingDestination, [SmartFilingReviewModel.Entry], pattern: String?,
        withoutPattern: String?)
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
        case .folderHead(let destination, _, _, _): .folder(destination.folder)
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
                [
                    .folderHead(
                        folder, entries, pattern: model.pattern(of: folder),
                        withoutPattern: model.withoutPattern(of: folder))
                ]
                    + entries.map(Self.file)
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
    /// What says more about a row gives way before the row's own name does.
    private static let asideResistance = NSLayoutConstraint.Priority.defaultLow - 1
    /// A spacer takes the room nothing else in its row wants.
    private static let spacerHugging = NSLayoutConstraint.Priority(1)

    func makeView(for sheet: SmartFilingReviewController) -> NSView {
        switch self {
        case .severalHead:
            return Self.head(
                String(localized: "Choose a folder for these files"))
        case .unknownHead:
            return Self.head(
                String(localized: "No suggestion: these stay where they are"))
        case .folderHead(let destination, let entries, let pattern, let withoutPattern):
            return Self.folderHead(
                destination, entries, pattern: pattern, withoutPattern: withoutPattern,
                for: sheet)
        case .file(let entry): return Self.file(entry, for: sheet)
        case .open(let entry): return Self.open(entry, for: sheet)
        }
    }

    private static func head(_ title: String) -> NSView {
        row([SettingsList.subheading(title)], top: headInset)
    }

    private static func folderHead(
        _ destination: SmartFilingDestination, _ entries: [SmartFilingReviewModel.Entry],
        pattern: String?, withoutPattern: String?, for sheet: SmartFilingReviewController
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
        let note = SettingsList.caption(about ?? "")
        note.setContentCompressionResistancePriority(asideResistance, for: .horizontal)
        let other = button(for: entries, sheet: sheet)
        other.showOther()
        let head = row([path, note, spacer(), other], top: headInset)
        guard let pattern else {
            guard let withoutPattern else { return head }
            // Why the names stay as they are, where the pattern would be (ADR 0194).
            let why = SettingsList.caption(withoutPattern)
            why.toolTip = withoutPattern
            why.setAccessibilityIdentifier("smartFilingReviewNoPattern")
            return stacked(why, below: head, under: path)
        }
        // Only read here: it is changed in Suggest Names or the folder's settings.
        let shown = NSTextField(labelWithAttributedString: PatternText.coloured(pattern))
        shown.lineBreakMode = .byTruncatingTail
        shown.toolTip = pattern
        shown.setAccessibilityIdentifier("smartFilingReviewPattern")
        return stacked(shown, below: head, under: path)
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
        let field = SmartFilingNameField(
            entry.name, marks: entry.marks,
            color: entry.hasInvalidName || entry.clashes ? Tint.problem : .labelColor
        ) { model.setName($0, of: entry.id) }
        field.isEnabled = entry.isIncluded
        field.toolTip = problem(of: entry)
        field.setAccessibilityLabel(String(localized: "New name of \(shown)"))
        let line = row([include, name, arrow, field, folderButton(for: entry, sheet: sheet)])
        guard let problem = problem(of: entry) else { return line }
        // Below the name, in its colour, so it reads without the pointer on the field.
        let text = NSTextField(wrappingLabelWithString: problem)
        text.font = TextStyle.small
        text.textColor = Tint.problem
        text.setAccessibilityIdentifier("smartFilingReviewProblem")
        return stacked(text, below: line, under: field, indent: problemIndent)
    }

    /// `line` with `text` below it, from where `above` starts to where it ends.
    private static func stacked(
        _ text: NSView, below line: NSView, under above: NSView, indent: CGFloat = 0
    ) -> NSView {
        let view = NSView()
        for part in [line, text] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: view.topAnchor),
            line.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // Under `above` itself: the line's own bottom inset is too small to clear a field.
            text.topAnchor.constraint(equalTo: above.bottomAnchor),
            text.leadingAnchor.constraint(equalTo: above.leadingAnchor, constant: indent),
            text.trailingAnchor.constraint(
                lessThanOrEqualTo: line.trailingAnchor, constant: -inset),
            text.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -inset / 2),
        ])
        return view
    }

    /// Why a name cannot be filed: it cannot be used, or a file above wants it too, the
    /// line Suggest Names shows for that (ADR 0064). Else what there is to check about the
    /// period in it (ADR 0207).
    private static func problem(of entry: SmartFilingReviewModel.Entry) -> String? {
        if entry.hasInvalidName { return String(localized: "This name cannot be used") }
        if entry.clashes { return NameReviewText.text(for: .duplicateInBatch) }
        return entry.periodNote.flatMap(NameReviewText.text(for:))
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
        about.setContentCompressionResistancePriority(asideResistance, for: .horizontal)
        let choose = button(for: [entry], sheet: sheet)
        choose.showChooseFolder(isMenu: entry.offersFolders)
        return row([name, about, spacer(), choose])
    }

    /// The button that sends one file to another folder, with the menu of its group's Other
    /// (ADR 0188).
    private static func folderButton(
        for entry: SmartFilingReviewModel.Entry, sheet: SmartFilingReviewController
    ) -> NSView {
        let button = button(for: [entry], following: true, sheet: sheet)
        button.showFolder(for: ProposedName.shownName(fromDisk: entry.item.name))
        button.setAccessibilityIdentifier("smartFilingReviewFileFolder")
        return button
    }

    /// A button that sends `entries` to another folder. With `following`, the file is kept
    /// in view there.
    private static func button(
        for entries: [SmartFilingReviewModel.Entry], following: Bool = false,
        sheet: SmartFilingReviewController
    ) -> SmartFilingChoiceButton {
        let button = SmartFilingChoiceButton()
        button.run = { [weak sheet, weak button] in
            if let button {
                sheet?.chooseOther(for: entries, under: button, following: following)
            }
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
        spacer.setContentHuggingPriority(spacerHugging, for: .horizontal)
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
