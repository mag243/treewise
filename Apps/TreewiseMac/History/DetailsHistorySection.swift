import AppKit
import Observation
import TreewiseCore
import TreewiseUI

/// Last Changes in the details pane (ADR 0153): the selected item's last three commits,
/// each opening the history window on it, and Show History…. It stays empty while git
/// reads, says "No commits yet" for an item without any, and is not there for an item
/// outside a repository or while git status is off. It reads only while the pane shows.
@MainActor
final class DetailsHistorySection: NSStackView {
    private static let spacing: CGFloat = 6
    private static let lineSpacing: CGFloat = 1

    private let heading = NSTextField(labelWithString: String(localized: "Last Changes"))
    private let commits = NSStackView()
    private let empty = NSTextField(labelWithString: String(localized: "No commits yet"))
    private let button = NSButton()
    private var subject: FileHistorySubject?
    /// The history read, held where observation sees it change, so the section follows
    /// each new one.
    private let reading = Reading()
    private var model: FileHistoryModel? {
        get { reading.model }
        set { reading.model = newValue }
    }
    private var shownCommits: [GitCommit] = []

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = Self.spacing
        heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        heading.textColor = .secondaryLabelColor
        commits.orientation = .vertical
        commits.alignment = .leading
        commits.spacing = Self.spacing
        empty.font = .preferredFont(forTextStyle: .callout)
        empty.textColor = .secondaryLabelColor
        button.title = String(localized: "Show History…")
        button.bezelStyle = .push
        button.controlSize = .small
        button.target = self
        button.action = #selector(showHistory)
        setViews([heading, commits, empty, button], in: .top)
        commits.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        setAccessibilityIdentifier("lastChanges")
        isHidden = true
        Observing.follow(self) { $0.showModel() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows the history of `subject`, the one item selected; `nil` hides the section.
    func show(_ subject: FileHistorySubject?) {
        self.subject = subject
        isHidden = subject == nil
        readIfShown()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        readIfShown()
    }

    override func viewDidHide() {
        super.viewDidHide()
        stopReading()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopReading() } else { readIfShown() }
    }

    /// Reads the subject's last commits while the section can be seen.
    private func readIfShown() {
        guard let subject, window != nil, !isHiddenOrHasHiddenAncestor else {
            stopReading()
            return
        }
        guard model?.subject != subject else { return }
        model?.stop()
        let model = FileHistoryModel(
            subject: subject, reader: AppServices.gitHistory, watcher: AppServices.gitWatcher,
            limit: FileHistoryModel.recentCount)
        self.model = model
        model.start()
    }

    private func stopReading() {
        model?.stop()
        model = nil
    }

    private func showModel() {
        let read = model?.commits ?? []
        empty.isHidden = model == nil || model?.isReading == true || !read.isEmpty
        guard read != shownCommits else { return }
        shownCommits = read
        for view in commits.arrangedSubviews { view.removeFromSuperview() }
        for commit in read {
            let row = row(for: commit)
            commits.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: commits.widthAnchor).isActive = true
        }
    }

    private func row(for commit: GitCommit) -> NSView {
        let title = NSTextField(labelWithString: commit.subject)
        title.font = .preferredFont(forTextStyle: .callout)
        title.lineBreakMode = .byTruncatingTail
        let byline = NSTextField(labelWithString: HistoryText.shortByline(of: commit))
        byline.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        byline.textColor = .secondaryLabelColor
        byline.lineBreakMode = .byTruncatingTail
        for field in [title, byline] {
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let row = LastChangeRow(views: [title, byline]) { [weak self] in
            guard let subject = self?.subject else { return }
            HistoryWindows.show(subject, choosing: commit.id)
        }
        row.orientation = .vertical
        row.alignment = .leading
        row.spacing = Self.lineSpacing
        for field in [title, byline] {
            field.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor).isActive = true
        }
        row.setAccessibilityLabel(commit.subject)
        return row
    }

    @objc private func showHistory() {
        guard let subject else { return }
        HistoryWindows.show(subject)
    }
}

/// The history Last Changes reads, observed with what it holds.
@MainActor
@Observable
private final class Reading {
    var model: FileHistoryModel?
}

/// A commit in Last Changes: a click opens the history window on it.
@MainActor
private final class LastChangeRow: NSStackView {
    private let open: () -> Void

    init(views: [NSView], open: @escaping () -> Void) {
        self.open = open
        super.init(frame: .zero)
        setViews(views, in: .top)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(clicked)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func clicked() { open() }

    /// One button to VoiceOver, named by the commit's message, without its lines apart.
    override func accessibilityChildren() -> [Any]? { [] }

    override func accessibilityPerformPress() -> Bool {
        open()
        return true
    }
}
