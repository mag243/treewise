import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The Recognition list's one line in Settings › Names (ADR 0159): what the user added,
/// with Edit…, which opens the editor in a window of its own. Shown while an add-on that
/// reads contents is on, greyed with a note while it is off and the user has words, and
/// hidden otherwise.
@MainActor
final class RecognitionSection {
    private static let spacing: CGFloat = 6
    private static let groupPadding = NSSize(width: 12, height: 9)
    private static let offAlpha: CGFloat = 0.5

    private let settings: BrowserSettings
    private let heading = SettingsList.heading(String(localized: "Recognition"))
    private let summary = SettingsList.note("")
    private let offNote = SettingsList.note("")
    private lazy var edit = SettingsForm.button("Edit…") { [weak self] in self?.openEditor() }
    private var group = NSView()
    private var section = NSView()
    private var line = RecognitionLine.hidden
    private var builtIn = RecognitionList()
    /// Called after the line showed, hid or changed, so the pane takes its new height.
    var resized: (() -> Void)?

    init(settings: BrowserSettings) {
        self.settings = settings
    }

    /// The heading, the line in its group, and the note shown while the add-on is off.
    func makeView() -> NSView {
        group = lineGroup()
        let stack = NSStackView(views: [heading, group, offNote])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        section = stack
        Observing.follow(self) { $0.update() }
        return stack
    }

    /// Reads again which add-ons are on, as after a key entered in the Add-ons tab.
    func refresh() {
        Task { [weak self, settings] in
            let split = await AddOnsInUse.split(
                from: AppServices.moduleHost,
                licence: LaunchOptions.licenceKeeper(for: settings).context(),
                preferences: settings.addOns)
            let readers = (split.on + split.off).filter { !$0.names.neededContent.isEmpty }
            self?.builtIn = readers.first?.names.builtInWords ?? RecognitionList()
            self?.line = RecognitionLine.state(
                on: split.on, off: split.off, list: settings.recognition)
            self?.update()
        }
    }

    private func lineGroup() -> NSView {
        let title = NSTextField(
            labelWithString: String(localized: "Words and sender names to look for in documents"))
        let words = NSStackView(views: [title, summary])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = 2
        let row = NSStackView(views: [words, edit])
        row.alignment = .centerY
        row.distribution = .equalSpacing
        let box = AddOnCardStyle.group(
            fill: AddOnCardStyle.cardFill, border: .separatorColor,
            radius: AddOnCardStyle.cardRadius)
        box.contentViewMargins = Self.groupPadding
        box.contentView?.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        if let content = box.contentView {
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                row.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                row.topAnchor.constraint(equalTo: content.topAnchor),
                row.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        box.widthAnchor.constraint(equalToConstant: SettingsList.width).isActive = true
        return box
    }

    private func update() {
        // Read so a change to the list updates the line.
        let list = settings.recognition
        // Hidden whole, so the pane's stack leaves no room for it.
        section.isHidden = line == .hidden
        switch line {
        case .hidden:
            for view in [heading, group, offNote] { view.isHidden = true }
        case .shown:
            for view in [heading, group] { view.isHidden = false }
            offNote.isHidden = true
            group.alphaValue = 1
            summary.stringValue = RecognitionLine.summary(of: list)
        case .off(_, let addOn):
            for view in [heading, group, offNote] { view.isHidden = false }
            group.alphaValue = Self.offAlpha
            summary.stringValue = RecognitionLine.summary(of: list)
            offNote.stringValue = String(
                localized: "Used by \(addOn), which is off. Your words are kept.")
        }
        resized?()
    }

    private func openEditor() {
        RecognitionWindow.show(
            model: RecognitionListModel(settings: settings, builtIn: builtIn))
    }
}
