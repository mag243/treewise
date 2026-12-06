import AppKit
import TreewiseCore
import TreewiseUI

/// Reading, below the add-ons' cards: the year before (ADR 0090) and what add-ons found in
/// contents, which Clear empties (ADR 0059).
extension AddOnsSettingsTab {
    /// The width of a row of Reading and of the line between rows: the group's, less its
    /// padding and its edge.
    static var readingRowWidth: CGFloat {
        width - 2 * (groupPadding.width + AddOnCardStyle.edge)
    }

    /// The year before as a switch (ADR 0090) and what add-ons found in contents with Clear
    /// (ADR 0059), each with its title and note, in one group.
    func readingGroup() -> NSView {
        yearBeforeRow = readingRow(
            title: String(localized: "Also read names in the same folder a year before"),
            note: SettingsList.note(
                String(
                    localized:
                        "For an add-on that learns from last year, as in Administration/2025/Tax beside Administration/2026/Tax. Only names are read."
                )), control: yearBefore)
        cacheRow = readingRow(
            title: String(localized: "What add-ons found in contents"), note: cacheNote,
            control: clearCache)
        let rows = NSStackView(views: [yearBeforeRow, rowSeparator, cacheRow])
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = Self.groupPadding.height
        // As high as its rows: the list of cards above takes the pane's room.
        rows.setHuggingPriority(.required, for: .vertical)
        let group = AddOnCardStyle.group(
            fill: AddOnCardStyle.cardFill, border: .separatorColor,
            radius: AddOnCardStyle.cardRadius)
        group.contentViewMargins = Self.groupPadding
        group.contentView?.addSubview(rows)
        rows.translatesAutoresizingMaskIntoConstraints = false
        if let content = group.contentView {
            NSLayoutConstraint.activate([
                rows.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                rows.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                rows.topAnchor.constraint(equalTo: content.topAnchor),
                rows.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        group.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        return group
    }

    /// One row of Reading: its title and note on the left, its control on the right.
    private func readingRow(title: String, note: NSTextField, control: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        note.preferredMaxLayoutWidth =
            Self.readingRowWidth - control.fittingSize.width - Self.spacing
        let words = NSStackView(views: [label, note])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = Self.wordSpacing
        // The control keeps its size at the row's end, so the controls of both rows line up:
        // the words take the room that is left, which a stack leaves at its end otherwise.
        control.setContentHuggingPriority(.required, for: .horizontal)
        words.setHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [words, control])
        row.distribution = .fill
        row.alignment = .centerY
        row.spacing = Self.spacing
        // A width of its own, kept while the group's stack hides and shows it again.
        row.widthAnchor.constraint(equalToConstant: Self.readingRowWidth).isActive = true
        return row
    }

    /// The cache's note and Clear, dimmed with nothing kept.
    func showCache() {
        let kept = String(
            localized:
                "Kept on this Mac so a file is read once: dates, senders and numbers, never the text."
        )
        let files = cachedFiles ?? 0
        let count =
            files == 0
            ? String(localized: "Nothing kept.")
            : String(localized: "\(files) files.")
        cacheNote.stringValue = kept + " " + count
        clearCache.isEnabled = files > 0
    }

    func emptyCache() {
        Task { [weak self] in
            await AppServices.contentValues?.empty()
            self?.cachedFiles = 0
            self?.showCache()
        }
    }
}
