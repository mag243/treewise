import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The bar above a folder's list that says where the selected files belong, and files them
/// (ADR 0185, ADR 0188): one sentence with the reason below it, and the buttons that go with
/// what it says. It is as high in every case.
@MainActor
final class SmartFilingBarView: AccentBar {
    private static let textSpacing: CGFloat = 1

    let browser: BrowserState
    let model: SmartFilingBarModel
    private let line = SmartFilingLabel()
    private let reason = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private let close = NSButton()
    private lazy var file = ClosureButton(title: SmartFilingText.file) { [weak self] in
        self?.fileNow()
    }
    private lazy var review = ClosureButton(title: SmartFilingText.review) { [weak self] in
        self?.showReview()
    }
    /// Other ▾, Choose Folder ▾ or Choose Folder…, by what the bar says.
    private let other = SmartFilingChoiceButton()
    private lazy var settings = ClosureButton(title: String(localized: "Smart Filing Settings…")) {
        SettingsWindow.showSmartFiling()
    }

    init(browser: BrowserState) {
        self.browser = browser
        model = SmartFilingService.shared.bar(for: browser)
        super.init()
        let text = makeText()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        Self.setUpClose(close, target: self, action: #selector(dismissFile))
        close.setAccessibilityIdentifier("smartFilingBarClose")
        other.run = { [weak self] in self?.chooseOther() }
        let buttons: [(NSButton, String)] = [
            (file, "smartFilingBarFile"), (review, "smartFilingBarReview"),
            (other, "smartFilingBarOther"),
            (settings, "smartFilingBarSettings"),
        ]
        for (button, id) in buttons {
            button.controlSize = .small
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.setAccessibilityIdentifier(id)
        }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        setViews([spinner, text, spacer, settings, file, review, other, close], in: .leading)
        // Two lines are higher than the buttons the stack view measures itself by.
        NSLayoutConstraint.activate([
            text.topAnchor.constraint(equalTo: topAnchor, constant: Self.padding),
            text.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.padding),
        ])
        setAccessibilityIdentifier("smartFilingBar")
        Observing.follow(self) { $0.update() }
    }

    /// The sentence with the reason below it, both always at their full height.
    private func makeText() -> NSStackView {
        line.setAccessibilityIdentifier("smartFilingBarText")
        reason.font = .preferredFont(forTextStyle: .caption1)
        reason.textColor = .secondaryLabelColor
        reason.lineBreakMode = .byTruncatingTail
        reason.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        reason.setAccessibilityIdentifier("smartFilingBarReason")
        // The pane holds the bar to its least height, harder than a label holds its own.
        for label in [line, reason] {
            label.setContentCompressionResistancePriority(.required, for: .vertical)
        }
        let text = NSStackView(views: [line, reason])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = Self.textSpacing
        // The reason keeps its room when there is none, so the bar is as high in every case.
        text.detachesHiddenViews = false
        return text
    }

    /// Follows the files selected in the pane, and the proposals ready for them.
    func follow(_ selected: [FileItem]) {
        model.follow(selected)
    }

    private func update() {
        let shown = model.shown
        isHidden = shown == nil
        for button in [file, review, other, settings] as [NSButton] { button.isHidden = true }
        line.toolTip = nil
        line.onShortChange = nil
        reason.isHidden = false
        close.toolTip = nil
        switch shown {
        case .reading(let count):
            line.show(AttributedString(SmartFilingText.reading(count)))
        case .one(let entry):
            show(entry)
        case .inPlace(let entry):
            line.show(SmartFilingText.line(inPlace: entry.item))
            reason.stringValue = ""
            offerOther(String(localized: "Other"), isMenu: true)
        case .several:
            showSeveral()
        case .failed(let problem):
            line.show(AttributedString(SmartFilingText.text(for: problem)))
            reason.stringValue = ""
        case nil:
            break
        }
        showSpinner(while: shown)
    }

    private func showSpinner(while shown: SmartFilingBarModel.Shown?) {
        guard case .reading = shown else {
            spinner.isHidden = true
            return spinner.stopAnimation(nil)
        }
        reason.stringValue = ""
        spinner.isHidden = false
        spinner.startAnimation(nil)
    }

    private func show(_ entry: SmartFilingReviewModel.Entry) {
        let proposal = entry.proposal
        if let destination = entry.destination {
            line.show(SmartFilingText.line(filing: entry, in: destination))
            line.toolTip = SmartFilingText.path(destination)
            reason.stringValue = SmartFilingText.reason(destination, sender: proposal.sender) ?? ""
            file.isHidden = false
            file.isEnabled = entry.isFiled
            offerOther(String(localized: "Other"), isMenu: true)
        } else if !proposal.several.isEmpty {
            line.show(
                SmartFilingText.line(oneOf: proposal.several),
                orShort: SmartFilingText.shortLine(oneOf: proposal.several))
            line.toolTip = proposal.several.map(SmartFilingText.path).joined(separator: "\n")
            reason.stringValue = String(localized: "Choose one of these folders.")
            // The short line says the same, so the second goes while it shows.
            line.onShortChange = { [weak reason] isShort in reason?.isHidden = isShort }
            offerOther(String(localized: "Choose Folder"), isMenu: true)
        } else if SmartFilingService.shared.keeper.learned.isEmpty {
            line.show(
                AttributedString(localized: "Treewise has no folders to learn from yet."))
            reason.stringValue = String(
                localized:
                    "Point at the folders your documents go to, and it learns what belongs where."
            )
            settings.isHidden = false
        } else {
            line.show(SmartFilingText.line(unsure: proposal))
            reason.stringValue = ""
            offerOther(
                String(localized: "Choose Folder"), isMenu: !proposal.destinations.isEmpty)
        }
        if SmartFilingService.shared.keeper.proposals[entry.id] != nil {
            close.toolTip = String(localized: "Don't propose for this file")
        }
    }

    private func showSeveral() {
        guard let files = model.review else { return }
        line.show(SmartFilingText.line(several: files))
        line.toolTip = files.folders.map(SmartFilingText.path).joined(separator: "\n")
        reason.stringValue = SmartFilingText.detail(several: files)
        file.isHidden = files.onlyFolder == nil
        file.isEnabled = !files.moves.isEmpty
        review.isHidden = false
    }

    private func offerOther(_ title: String, isMenu: Bool) {
        other.isHidden = false
        other.show(title, isMenu: isMenu)
    }

    // MARK: - What the buttons do

    private func fileNow() {
        guard let moves = model.review?.moves, !moves.isEmpty else { return }
        file.isEnabled = false
        Task { [browser] in
            await SmartFilingService.shared.file(moves, in: browser)
            // A file that stayed, as one whose name was taken, can be filed again.
            file.isEnabled = true
        }
    }

    private func showReview() {
        guard let files = model.review, let window else { return }
        SmartFilingReviewSheet.present(files, browser: browser, on: window)
    }

    private func chooseOther() {
        guard let entry = model.review?.entries.first else { return }
        guard !entry.proposal.destinations.isEmpty || entry.destination != nil else {
            return chooseFolder()
        }
        var dismiss: (@MainActor () -> Void)?
        if SmartFilingService.shared.keeper.proposals[entry.id] != nil {
            dismiss = { [weak self] in self?.dismissFile() }
        }
        let menu = SmartFilingMenu.make(
            for: entry, choose: { [weak self] in self?.choose($0) },
            chooseFolder: { [weak self] in self?.chooseFolder() },
            keepName: { [weak self] in self?.model.keepName() }, dismiss: dismiss)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: other.bounds.height), in: other)
    }

    private func choose(_ destination: SmartFilingDestination) {
        Task { await model.choose(destination) }
    }

    private func chooseFolder() {
        guard let window else { return }
        SmartFilingService.chooseFolder(on: window) { [weak self] folder in
            self?.choose(SmartFilingDestination(chosen: folder))
        }
    }

    @objc private func dismissFile() {
        Task { await model.dismiss() }
    }
}
