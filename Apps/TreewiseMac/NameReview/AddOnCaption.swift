import AppKit
import TreewiseCore
import TreewiseUI

/// The small line below a pattern in the overview (ADR 0203): where the pattern comes from,
/// after the add-on's name where more than one is on, and at its end how many files are
/// being read, a trial's days, or the way to an add-on the user does not have.
@MainActor
final class AddOnCaption: NSStackView {
    private static let spacing: CGFloat = 8
    private static let separator = " · "

    private let model: NameReviewModel
    private let actions: AddOnBlockActions
    private let reading = NSProgressIndicator()

    init(model: NameReviewModel, actions: AddOnBlockActions) {
        self.model = model
        self.actions = actions
        super.init(frame: .zero)
        spacing = Self.spacing
        reading.style = .spinning
        reading.controlSize = .mini
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ module: NameReviewModule, isFirst: Bool) {
        setViews(source(of: module), in: .leading)
        var end: [NSView] = []
        if case .trial(let days)? = module.licence {
            end.append(text(LicenceText.state(.trial(daysLeft: days))))
        }
        if isFirst {
            // One turned off is chosen in Settings; one that may not work says how it could.
            end += model.modules.filter { !$0.isOn }.flatMap(offer)
            end += readingViews()
        }
        setViews(end, in: .trailing)
    }

    private func source(of module: NameReviewModule) -> [NSView] {
        let origin =
            model.followedTemplateName(for: module.id).map {
                String(localized: "from template “\($0)”")
            } ?? NameReviewText.origin(of: module)
        let isAlone = model.modules.filter(\.isOn).count < 2
        let words = isAlone ? origin : NameReviewText.name(of: module) + Self.separator + origin
        var views: [NSView] = [text(words)]
        guard module.origin == .notRecognized else { return views }
        let (model, id) = (model, module.id)
        views.append(
            LinkButton(String(localized: "Use Your Default: \(model.defaultPattern)")) {
                Task { await model.useDefaultPattern(id) }
            })
        return views
    }

    /// The offer to try an add-on never tried (ADR 0088), and to buy one whose trial ended.
    private func offer(_ module: NameReviewModule) -> [NSView] {
        let name = NameReviewText.name(of: module)
        switch module.licence {
        case .notTried:
            return [
                LinkButton(String(localized: "Try \(name)")) { [actions] in
                    actions.startTrial(module.id)
                }
            ]
        case .unlicensed:
            var views: [NSView] = [text(name + ": " + LicenceText.state(.unlicensed))]
            if module.description.purchaseURL != nil {
                let description = module.description
                views.append(LinkButton(String(localized: "Buy…")) { LicenceText.buy(description) })
            }
            views.append(
                LinkButton(String(localized: "Enter Licence Key…")) { [actions] in
                    actions.enterKey()
                })
            return views
        case .trial, .licensed, nil:
            return []
        }
    }

    private func readingViews() -> [NSView] {
        let count = model.readingCount
        guard count > 0 else {
            reading.stopAnimation(nil)
            return []
        }
        reading.startAnimation(nil)
        return [reading, text(String(localized: "Reading \(count) files…"))]
    }

    private func text(_ words: String) -> NSTextField {
        let label = NSTextField(labelWithString: words)
        label.font = TextStyle.small
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}
