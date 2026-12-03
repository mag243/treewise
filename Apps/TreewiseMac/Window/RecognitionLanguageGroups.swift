import AppKit
import TreewiseUI

/// Treewise's own words of the part shown in the Recognition list's editor, one folded
/// group per language of the Mac and English, each with its switch and why it is there; a
/// language turned off is dimmed, its words still readable (ADR 0162).
@MainActor
final class RecognitionLanguageGroups {
    private static let width: CGFloat = 420
    private static let dimmed: CGFloat = 0.5
    private static let spacing: CGFloat = 6

    private let model: RecognitionListModel
    private let heading = SettingsList.subheading(String(localized: "Treewise’s own"))
    private let groups = NSStackView()
    /// The languages whose words are shown open.
    private var open: Set<String> = []
    private(set) lazy var view: NSView = makeView()

    init(model: RecognitionListModel) {
        self.model = model
    }

    /// The line that says which languages documents are read in.
    static func readLine(_ languages: [String]) -> String {
        let names = languages.map {
            Locale.current.localizedString(forLanguageCode: $0) ?? $0
        }
        let list = ListFormatter.localizedString(byJoining: names)
        return String(localized: "Documents are read in \(list).")
    }

    private func makeView() -> NSView {
        groups.orientation = .vertical
        groups.alignment = .leading
        groups.spacing = Self.spacing
        let stack = NSStackView(views: [heading, groups])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        return stack
    }

    /// Shows the groups of the part chosen, as the model has them now.
    func update() {
        let languages = model.languages.filter { !model.builtInWords(in: $0).isEmpty }
        view.isHidden = languages.isEmpty
        groups.setViews(languages.map(group), in: .leading)
    }

    private func group(_ language: String) -> NSView {
        let words = model.builtInWords(in: language)
        let isOn = model.isOn(language)
        let disclosure = ClosureButton(title: "") { [weak self] in self?.toggle(language) }
        disclosure.setButtonType(.pushOnPushOff)
        disclosure.bezelStyle = .disclosure
        disclosure.state = open.contains(language) ? .on : .off
        disclosure.setAccessibilityLabel(RecognitionListModel.ownName(of: language))
        let name = NSTextField(
            labelWithString: "\(RecognitionListModel.ownName(of: language)) (\(words.count))")
        name.font = .boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        let why = NSTextField(labelWithString: reason(for: language))
        why.font = .preferredFont(forTextStyle: .caption1)
        why.textColor = .secondaryLabelColor
        let model = model
        let control = ClosureSwitch(label: RecognitionListModel.ownName(of: language)) { on in
            model.setLanguage(language, on: on)
        }
        control.state = isOn ? .on : .off
        control.isEnabled = !isOn || model.canTurnOff(language)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let header = NSStackView(views: [disclosure, name, spacer, why, control])
        header.spacing = Self.spacing
        header.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        let list = SettingsList.note(words.joined(separator: ", "), width: Self.width)
        list.isHidden = !open.contains(language)
        for view in [name, list] { view.alphaValue = isOn ? 1 : Self.dimmed }
        let stack = NSStackView(views: [header, list])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        return stack
    }

    private func reason(for language: String) -> String {
        model.isTheMacs(language)
            ? String(localized: "A language of your Mac")
            : String(localized: "For international documents")
    }

    private func toggle(_ language: String) {
        if open.remove(language) == nil { open.insert(language) }
        update()
    }
}
