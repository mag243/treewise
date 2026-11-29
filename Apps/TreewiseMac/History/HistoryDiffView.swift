import AppKit
import TreewiseCore
import TreewiseUI

/// The right side of a history window (ADR 0153): what the chosen commit is, or that the
/// changes are not committed, and its changes as a diff whose text can be selected and
/// copied; under a diff cut short, a bar with Show All.
@MainActor
final class HistoryDiffView: NSView {
    private static let padding: CGFloat = 10
    private static let headingSpacing: CGFloat = 2
    private static let textInset = NSSize(width: 4, height: 6)
    /// Wide enough that no diff line wraps; the view scrolls sideways instead.
    private static let unwrapped: CGFloat = 1_000_000

    private let title = NSTextField(wrappingLabelWithString: "")
    private let byline = NSTextField(labelWithString: "")
    private let text: NSTextView
    private let scroll = NSScrollView()
    private let partBar = NSStackView()
    private let partLabel = NSTextField(labelWithString: "")
    private let showAllButton = NSButton()
    private let showAll: () -> Void
    private var shown: GitDiff?
    /// The selection Show All reads the whole diff of, while it reads.
    private var readingAll: FileHistorySelection?
    private var selection: FileHistorySelection?

    init(showAll: @escaping () -> Void) {
        self.showAll = showAll
        let storage = NSTextStorage()
        let layout = DiffLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(
            size: NSSize(width: Self.unwrapped, height: .greatestFiniteMagnitude))
        container.widthTracksTextView = false
        layout.addTextContainer(container)
        text = NSTextView(frame: .zero, textContainer: container)
        super.init(frame: .zero)
        setUpText()
        setUpPartBar()
        let heading = makeHeading()
        let rows = NSStackView(views: [heading, Self.line(), scroll, partBar])
        rows.orientation = .vertical
        rows.spacing = 0
        rows.distribution = .fill
        rows.alignment = .leading
        for row in rows.arrangedSubviews {
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        heading.setHuggingPriority(.defaultHigh, for: .vertical)
        partBar.setHuggingPriority(.defaultHigh, for: .vertical)
        rows.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rows)
        NSLayoutConstraint.activate([
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.topAnchor.constraint(equalTo: topAnchor),
            rows.bottomAnchor.constraint(equalTo: bottomAnchor),
            title.widthAnchor.constraint(
                lessThanOrEqualTo: heading.widthAnchor, constant: -2 * Self.padding),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The chosen commit's message above who made it, when, and its hash.
    private func makeHeading() -> NSStackView {
        let heading = NSStackView(views: [title, byline])
        heading.orientation = .vertical
        heading.alignment = .leading
        heading.spacing = Self.headingSpacing
        heading.edgeInsets = NSEdgeInsets(
            top: Self.padding, left: Self.padding, bottom: Self.padding, right: Self.padding)
        title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        title.isSelectable = true
        byline.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        byline.textColor = .secondaryLabelColor
        byline.isSelectable = true
        return heading
    }

    /// Shows what is chosen in `model` and its changes once read. While Show All reads,
    /// the part read stays.
    func show(_ model: FileHistoryModel) {
        showHeading(model)
        selection = model.selection
        let diff = model.diff
        if readingAll != model.selection || diff != nil { readingAll = nil }
        let isReadingAll = readingAll != nil
        partBar.isHidden = !isReadingAll && diff?.isComplete != false
        showAllButton.isEnabled = !isReadingAll
        partLabel.stringValue =
            isReadingAll
            ? String(localized: "Reading…")
            : String(localized: "Showing the first part of this change.")
        guard !isReadingAll, diff != shown else { return }
        shown = diff
        text.textStorage?.setAttributedString(diff.map(DiffText.make) ?? NSAttributedString())
        text.scrollToBeginningOfDocument(nil)
    }

    private func showHeading(_ model: FileHistoryModel) {
        let commit: GitCommit? =
            if case .commit(let id) = model.selection {
                model.commits.first { $0.id == id }
            } else {
                nil
            }
        if model.selection == .uncommitted {
            title.stringValue = String(localized: "Uncommitted changes")
            byline.stringValue = String(
                localized: "What \(model.subject.name) holds on disk against the last commit")
        } else if let commit {
            title.stringValue = commit.message
            byline.stringValue = HistoryText.byline(of: commit)
        } else {
            title.stringValue = ""
            byline.stringValue = ""
        }
    }

    private func setUpText() {
        text.isEditable = false
        text.isSelectable = true
        text.isRichText = false
        text.drawsBackground = true
        text.backgroundColor = .textBackgroundColor
        text.textContainerInset = Self.textInset
        text.isHorizontallyResizable = true
        text.isVerticallyResizable = true
        text.maxSize = NSSize(width: Self.unwrapped, height: .greatestFiniteMagnitude)
        text.autoresizingMask = [.width]
        text.setAccessibilityIdentifier("historyDiff")
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
    }

    private func setUpPartBar() {
        partLabel.textColor = .secondaryLabelColor
        partLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        showAllButton.title = String(localized: "Show All")
        showAllButton.bezelStyle = .push
        showAllButton.controlSize = .small
        showAllButton.target = self
        showAllButton.action = #selector(showAllPressed)
        partBar.setViews([partLabel], in: .leading)
        partBar.setViews([showAllButton], in: .trailing)
        partBar.edgeInsets = NSEdgeInsets(
            top: Self.padding / 2, left: Self.padding, bottom: Self.padding / 2,
            right: Self.padding)
        partBar.isHidden = true
    }

    @objc private func showAllPressed() {
        readingAll = selection
        partLabel.stringValue = String(localized: "Reading…")
        showAllButton.isEnabled = false
        showAll()
    }

    private static func line() -> NSView {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}
