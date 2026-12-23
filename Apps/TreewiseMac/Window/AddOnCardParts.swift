import AppKit
import TreewiseCore
import TreewiseUI

/// A switch that reports its state to a closure; it has no title, so it is named for
/// accessibility.
@MainActor
final class ClosureSwitch: NSSwitch {
    private let change: @MainActor (Bool) -> Void

    init(label: String, change: @escaping @MainActor (Bool) -> Void) {
        self.change = change
        super.init(frame: .zero)
        controlSize = .small
        setAccessibilityLabel(label)
        target = self
        action = #selector(changed)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func changed() {
        change(state == .on)
    }
}

/// The look of an add-on's card and its parts (ADR 0092): rounded groups as in System
/// Settings, badges by licence and labels by kind of field.
@MainActor
enum AddOnCardStyle {
    static let cardRadius: CGFloat = 10
    static let pillRadius: CGFloat = 6
    private static let lightFill: CGFloat = 0.75
    private static let darkFill: CGFloat = 0.06
    private static let pillMargins = NSSize(width: 7, height: 2)

    /// The fill of a card: lighter than the window, in both appearances.
    static let cardFill = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor.white.withAlphaComponent(isDark ? darkFill : lightFill)
    }

    /// The width of a group's edge.
    static let edge: CGFloat = 1

    /// A rounded group of `fill` with an edge of `border`. The edge takes its width from
    /// the group's inside, beside the margins.
    static func group(
        fill: NSColor, border: NSColor, radius: CGFloat, borderWidth: CGFloat = edge
    ) -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.fillColor = fill
        box.borderColor = border
        box.borderWidth = borderWidth
        box.cornerRadius = radius
        box.contentViewMargins = .zero
        return box
    }

    /// `label` on a light fill of `color`, as a badge.
    static func pill(_ label: NSTextField, color: NSColor) -> NSBox {
        let box = group(
            fill: color.withAlphaComponent(Tint.accentFill),
            border: .clear, radius: pillRadius)
        box.contentViewMargins = pillMargins
        box.contentView?.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        if let content = box.contentView {
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                label.topAnchor.constraint(equalTo: content.topAnchor),
                label.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        return box
    }

    /// That an add-on is in beta, and while it may not work, how it is to be had
    /// (ADR 0197).
    static func betaNote(_ tone: AddOnCard.Tone, width: CGFloat) -> NSView {
        let text =
            tone != .beta
            ? String(localized: "This add-on is in beta.")
            : String(
                localized:
                    "This add-on is in beta and not open to everyone yet. It works only with a licence key for it."
            )
        let note = NSTextField(wrappingLabelWithString: text)
        note.font = .preferredFont(forTextStyle: .caption1)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = width
        return note
    }

    /// The colour of a badge, by the add-on's licence.
    static func color(of tone: AddOnCard.Tone) -> NSColor {
        switch tone {
        case .free: .secondaryLabelColor
        case .licensed: .systemGreen
        case .trial: .systemPurple
        case .notTried: .systemBlue
        case .needsLicence: .systemOrange
        case .beta: .systemIndigo
        }
    }

    /// The colour of a field's label, by its kind.
    static func color(of kind: RecognizedField.Kind) -> NSColor {
        switch kind {
        case .date: .systemBlue
        case .series: .systemPurple
        case .text: .systemGreen
        case .choice: .systemOrange
        }
    }

    /// The kinds of field, each with its colour, for under the labels.
    /// The legend of the kinds `fields` hold, and of no other.
    static func legend(of fields: [RecognizedField]) -> NSView {
        let names: [RecognizedField.Kind: String] = [
            .date: String(localized: "Dates"), .series: String(localized: "Series"),
            .text: String(localized: "Text"), .choice: String(localized: "Choice"),
        ]
        return LegendView(
            kinds: RecognizedField.kinds(of: fields).map { ($0, names[$0] ?? "") })
    }
}

/// The kinds of field, each a mark in its colour and its name, side by side from the
/// leading edge. Placed by frame and sized to them, so no stack can spread them out when
/// the card is laid out again.
@MainActor
final class LegendView: NSView {
    private static let mark: CGFloat = 8
    private static let markSpacing: CGFloat = 4
    private static let itemSpacing: CGFloat = 12

    override var isFlipped: Bool { true }

    init(kinds: [(RecognizedField.Kind, String)]) {
        var placed: [(NSView, NSRect)] = []
        var x: CGFloat = 0
        let labels = kinds.map { _, name in
            let label = NSTextField(labelWithString: name)
            label.font = .preferredFont(forTextStyle: .caption2)
            label.textColor = .secondaryLabelColor
            return label
        }
        let height = labels.map(\.fittingSize.height).max() ?? Self.mark
        for ((kind, _), label) in zip(kinds, labels) {
            let mark = ColourMark(color: AddOnCardStyle.color(of: kind))
            placed.append(
                (
                    mark,
                    NSRect(x: x, y: (height - Self.mark) / 2, width: Self.mark, height: Self.mark)
                ))
            x += Self.mark + Self.markSpacing
            let size = label.fittingSize
            placed.append(
                (
                    label,
                    NSRect(
                        x: x, y: (height - size.height) / 2, width: size.width, height: size.height)
                ))
            x += size.width + Self.itemSpacing
        }
        let width = max(0, x - Self.itemSpacing)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        for (view, frame) in placed {
            view.frame = frame
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: height),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}

/// A small rounded square in a colour, drawn in the view's appearance.
@MainActor
final class ColourMark: NSView {
    private static let radius: CGFloat = 2
    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Self.radius, yRadius: Self.radius).fill()
    }
}

/// The fields an add-on recognizes, each as a label with its example, wrapped over as
/// many lines as `width` needs (ADR 0092).
@MainActor
final class RecognizedFieldsView: NSView {
    private static let spacing: CGFloat = 5

    override var isFlipped: Bool { true }

    init(_ fields: [RecognizedField], width: CGFloat) {
        var placed: [(NSView, NSRect)] = []
        var origin = NSPoint.zero
        var lineHeight: CGFloat = 0
        for field in fields {
            let chip = FieldChip(field)
            let size = chip.frame.size
            if origin.x > 0, origin.x + size.width > width {
                origin = NSPoint(x: 0, y: origin.y + lineHeight + Self.spacing)
                lineHeight = 0
            }
            placed.append((chip, NSRect(origin: origin, size: size)))
            origin.x += size.width + Self.spacing
            lineHeight = max(lineHeight, size.height)
        }
        let height = origin.y + lineHeight
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        for (chip, frame) in placed {
            chip.frame = frame
            addSubview(chip)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(
            fields.map { "\($0.token) \($0.example)" }.joined(separator: ", "))
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: height),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}

/// One field as a label: the field in the colour of its kind and its example, on a light
/// fill of that colour with an edge. It draws itself and knows its size, so the fields can
/// be placed by frame.
@MainActor
final class FieldChip: NSView {
    private static let margins = NSSize(width: 7, height: 2)
    private static let fill: CGFloat = 0.14
    private static let edge: CGFloat = 0.35
    private let text: NSAttributedString
    private let color: NSColor

    override var isFlipped: Bool { true }

    init(_ field: RecognizedField) {
        color = AddOnCardStyle.color(of: field.kind)
        text = Self.text(of: field, color: color)
        let size = text.size()
        super.init(
            frame: NSRect(
                x: 0, y: 0, width: ceil(size.width) + 2 * Self.margins.width,
                height: ceil(size.height) + 2 * Self.margins.height))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        // Drawn in the view's appearance, so the colours follow light and dark.
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: AddOnCardStyle.pillRadius,
            yRadius: AddOnCardStyle.pillRadius)
        color.withAlphaComponent(Self.fill).setFill()
        shape.fill()
        color.withAlphaComponent(Self.edge).setStroke()
        shape.stroke()
        text.draw(at: NSPoint(x: Self.margins.width, y: Self.margins.height))
    }

    private static func text(of field: RecognizedField, color: NSColor) -> NSAttributedString {
        let size = NSFont.preferredFont(forTextStyle: .caption1).pointSize
        let text = NSMutableAttributedString(
            string: field.token,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: size, weight: .medium),
                .foregroundColor: color,
            ])
        if !field.example.isEmpty {
            text.append(
                NSAttributedString(
                    string: "  " + field.example,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: size),
                        .foregroundColor: NSColor.secondaryLabelColor,
                    ]))
        }
        return text
    }
}
