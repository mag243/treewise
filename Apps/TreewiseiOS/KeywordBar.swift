import TreewiseCore
import UIKit

/// The bar of keywords above the keyboard of a field where a pattern is typed (ADR 0157):
/// { } Keyword outside a keyword, which writes `{`; inside one the field's keywords as chips,
/// each with today's example, swiped sideways when they do not fit; a tap writes the keyword.
/// The rules are `KeywordCompletion`'s, shared with the Mac (ADR 0156).
@MainActor
final class KeywordBar: UIInputView {
    private static let height: CGFloat = 50
    private static let spacing: CGFloat = 8
    private static let inset: CGFloat = 8
    private static let top: CGFloat = 4

    private weak var field: UITextField?
    /// The keywords the field takes, read each time the bar changes.
    var keywords: @MainActor () -> [CompletionKeyword] = { [] }
    private let scroll = UIScrollView()
    private let row = UIStackView()
    private var completion: KeywordCompletion?

    init(field: UITextField) {
        self.field = field
        super.init(
            frame: CGRect(x: 0, y: 0, width: 0, height: Self.height), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = Self.spacing
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(row)
        addSubview(scroll)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            scroll.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(
                equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: Self.inset),
            row.trailingAnchor.constraint(
                equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -Self.inset),
            // At the bar's top: at the screen's foot, as with a hardware keyboard on the iPad,
            // iPadOS keeps the bar this height and draws the home indicator over its lowest points.
            row.topAnchor.constraint(
                equalTo: scroll.frameLayoutGuide.topAnchor, constant: Self.top),
        ])
        accessibilityIdentifier = "keywordBar"
        show()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The text or the cursor changed: shows the chips for the keyword being typed, or
    /// { } Keyword where none is.
    func update() {
        guard let field, let range = field.selectedTextRange, range.isEmpty else {
            completion = nil
            return show()
        }
        let cursor = field.offset(from: field.beginningOfDocument, to: range.start)
        completion = KeywordCompletion(
            text: field.text ?? "", cursor: cursor, keywords: keywords())
        show()
    }

    private func show() {
        for view in row.arrangedSubviews { view.removeFromSuperview() }
        guard let completion else {
            row.addArrangedSubview(
                chip(
                    String(localized: "{ } Keyword"), String(localized: "Insert a Field"),
                    isStart: true, identifier: "keyword start"
                ) { [weak self] in self?.field?.insertText("{") })
            return
        }
        for (index, shown) in completion.rows.enumerated() {
            row.addArrangedSubview(
                chip(
                    shown.shown, Self.subtitle(of: shown), isStart: false,
                    identifier: "keyword \(shown.shown)"
                ) { [weak self] in self?.take(index) })
        }
        scroll.setContentOffset(.zero, animated: false)
    }

    private func take(_ index: Int) {
        guard let field, let completion, completion.rows.indices.contains(index) else { return }
        let written = completion.writing(completion.rows[index], in: field.text ?? "")
        field.text = written.text
        if let place = field.position(from: field.beginningOfDocument, offset: written.cursor) {
            field.selectedTextRange = field.textRange(from: place, to: place)
        }
        // Tells the field's owner, which keeps the text and colours it.
        field.sendActions(for: .editingChanged)
        update()
    }

    private func chip(
        _ title: String, _ subtitle: String?, isStart: Bool, identifier: String,
        action: @escaping () -> Void
    ) -> UIButton {
        var configuration: UIButton.Configuration = isStart ? .borderedProminent() : .gray()
        configuration.title = title
        configuration.subtitle = subtitle
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font =
                isStart
                ? .preferredFont(forTextStyle: .subheadline)
                : .monospacedSystemFont(
                    ofSize: UIFont.preferredFont(forTextStyle: .subheadline).pointSize,
                    weight: .regular)
            return attributes
        }
        configuration.cornerStyle = .medium
        configuration.buttonSize = .small
        configuration.titlePadding = 0
        let button = UIButton(
            configuration: configuration, primaryAction: UIAction { _ in action() })
        button.accessibilityIdentifier = identifier
        // A chip is as wide as its longer line; the bar scrolls instead of squeezing it.
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    private static func subtitle(of row: KeywordCompletion.Row) -> String? {
        // Every chip has a second line, so they are the same height.
        switch row {
        case .keyword(let keyword): keyword.example ?? keyword.what
        case .choosingFormat: String(localized: "Choose a Format")
        case .format(_, let format): format.example ?? format.what
        }
    }
}
