import AppKit
import TreewiseUI

/// The rows of Settings › General for what comes from outside Treewise (ADR 0177): where
/// such a folder opens, the switch that makes Treewise the Mac's file viewer in Finder's
/// place, and whether it is turned on again unasked.
@MainActor
final class FileViewerSettingsRows {
    private static let placements: [OutsidePlacement] = [.newTab, .newWindow]
    /// How far the option under the switch stands in from it, as a checkbox's own box.
    private static let optionIndent: CGFloat = 20

    private let model: FileViewerModel
    private lazy var placement = SettingsForm.popUp(
        [String(localized: "A new tab"), String(localized: "A new window")],
        accessibilityLabel: "Folders from other apps open in"
    ) { [model] in model.outsideOpensIn = Self.placements[$0] }
    private lazy var replacesFinder = SettingsForm.checkbox(
        "Show files in Treewise instead of Finder"
    ) { [model] in
        if !$0 {
            model.turnOff()
        } else if !model.turnOn() {
            FileViewerQuestion.showFailure()
        }
    }
    private lazy var turnsOnAgain = SettingsForm.checkbox(
        "Turn on again when macOS turns it off"
    ) { [model] in model.turnsOnAgainUnasked = $0 }

    init(model: FileViewerModel) {
        self.model = model
    }

    /// Adds the rows to `form`.
    func add(to form: SettingsForm) {
        form.row("Folders from other apps open in:", placement)
        form.row(nil, replacesFinder)
        form.note(
            "Show in Finder in other apps then opens Treewise. It works in most apps, and not for the desktop.",
            width: SettingsForm.noteWidth)
        let indented = NSStackView(views: [turnsOnAgain])
        indented.edgeInsets.left = Self.optionIndent
        form.row(nil, indented)
    }

    /// Shows the model's state; the option is for a switch that is on.
    func update() {
        placement.selectItem(at: Self.placements.firstIndex(of: model.outsideOpensIn) ?? 0)
        replacesFinder.state = model.isOn ? .on : .off
        turnsOnAgain.state = model.turnsOnAgainUnasked ? .on : .off
        turnsOnAgain.isEnabled = model.isOn
    }
}
