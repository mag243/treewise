import TreewiseCore
import UIKit

/// The bar of keywords above the keyboard of a field where a pattern is typed (ADR 0157):
/// { } Keyword outside a keyword, which writes `{`; inside one the field's keywords as chips,
/// each with today's example, swiped sideways when they do not fit; a tap writes the keyword.
/// The rules are `KeywordCompletion`'s, shared with the Mac (ADR 0156). It looks like a row of
/// the keyboard's own keys; at the screen's foot, as with a hardware keyboard on the iPad,
/// where iPadOS keeps it short over the home indicator, its keys are lower.
@MainActor
final class KeywordBar: UIInputView {
    /// A key's height: as the iPhone keyboard's letters, or the iPad keyboard's top row; and
    /// its height at the screen's foot.
    private static let phoneKeyHeight: CGFloat = 44
    private static let padKeyHeight: CGFloat = 58
    private static var keyHeight: CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad ? padKeyHeight : phoneKeyHeight
    }
    private static let compactKeyHeight: CGFloat = 36
    /// The room above and below the keys, as between the keyboard's rows.
    private static let rowGap: CGFloat = 6
    /// The bar's height at the screen's foot, which iPadOS keeps.
    private static let compactHeight: CGFloat = 50
    private static let compactTop: CGFloat = 4
    private static let spacing: CGFloat = 6
    private static let inset: CGFloat = 4
    /// A key's corners, as the keyboard's: rounder on iOS 26's keyboard of glass.
    private static let glassKeyCorner: CGFloat = 12
    private static let plainKeyCorner: CGFloat = 8
    private static var keyCorner: CGFloat {
        if #available(iOS 26, *) { return glassKeyCorner }
        return plainKeyCorner
    }
    private static let keyPadding: CGFloat = 12
    private static let keyShadowOpacity: Float = 0.3

    private weak var field: UITextField?
    /// The keywords the field takes, read each time the bar changes.
    var keywords: @MainActor () -> [CompletionKeyword] = { [] }
    private let scroll = UIScrollView()
    private let row = UIStackView()
    private var completion: KeywordCompletion?
    /// Whether the bar is at the screen's foot, with no on-screen keyboard under it.
    private var isCompact = false
    private lazy var barHeight = heightAnchor.constraint(
        equalToConstant: Self.keyHeight + 2 * Self.rowGap)
    private lazy var rowCentre = row.centerYAnchor.constraint(
        equalTo: scroll.frameLayoutGuide.centerYAnchor)
    private lazy var rowTop = row.topAnchor.constraint(
        equalTo: scroll.frameLayoutGuide.topAnchor, constant: Self.compactTop)

    init(field: UITextField) {
        self.field = field
        super.init(
            frame: CGRect(x: 0, y: 0, width: 0, height: Self.keyHeight + 2 * Self.rowGap),
            inputViewStyle: .keyboard)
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
            barHeight, rowCentre,
            scroll.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(
                equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: Self.inset),
            row.trailingAnchor.constraint(
                equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -Self.inset),
        ])
        accessibilityIdentifier = "keywordBar"
        // Without the iPad's shortcuts, undo, redo and paste, its row between this bar and the
        // keys goes away, so the keywords sit on the keyboard as on the iPhone; they stay in
        // the field's menu, in the three-finger gestures and on a hardware keyboard.
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        show()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// At the screen's foot the bar has the home indicator under it: iPadOS keeps it short
    /// there, so its keys are lower and at its top.
    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        let compact = safeAreaInsets.bottom > 0
        guard compact != isCompact else { return }
        isCompact = compact
        barHeight.constant = compact ? Self.compactHeight : Self.keyHeight + 2 * Self.rowGap
        rowCentre.isActive = !compact
        rowTop.isActive = compact
        show()
    }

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

    /// A key of the bar: the keyword in a mono font with its example under it, in the
    /// keyboard's keys' colour, corners and shadow; { } Keyword in the tint.
    private func chip(
        _ title: String, _ subtitle: String?, isStart: Bool, identifier: String,
        action: @escaping () -> Void
    ) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.subtitle = subtitle
        configuration.titleAlignment = .center
        configuration.titlePadding = 0
        configuration.baseForegroundColor = isStart ? .white : .label
        configuration.background.backgroundColor = isStart ? tintColor : Self.keyColor
        configuration.background.cornerRadius = Self.keyCorner
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 0, leading: Self.keyPadding, bottom: 0, trailing: Self.keyPadding)
        let size = UIFont.preferredFont(forTextStyle: .subheadline).pointSize
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font =
                isStart
                ? .systemFont(ofSize: size, weight: .semibold)
                : .monospacedSystemFont(ofSize: size, weight: .medium)
            return attributes
        }
        configuration.subtitleTextAttributesTransformer =
            UIConfigurationTextAttributesTransformer {
                var attributes = $0
                attributes.font = .preferredFont(forTextStyle: .caption2)
                attributes.foregroundColor = isStart ? .white : .secondaryLabel
                return attributes
            }
        let button = UIButton(
            configuration: configuration, primaryAction: UIAction { _ in action() })
        button.accessibilityIdentifier = identifier
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = Self.keyShadowOpacity
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 0
        button.heightAnchor.constraint(
            equalToConstant: isCompact ? Self.compactKeyHeight : Self.keyHeight
        ).isActive = true
        // A key is as wide as its longer line; the bar scrolls instead of squeezing it.
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    /// The colour of the keyboard's letter keys: white in light, grey in dark.
    private static let keyColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.42, alpha: 1) : UIColor(white: 1, alpha: 1)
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
