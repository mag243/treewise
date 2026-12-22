import AppKit

/// Content of a fixed width that starts at the top and scrolls when it is higher than the
/// room there is, so it never makes the window higher (ADR 0195). Where the user has scroll
/// bars always shown, the view is wider by a bar, so the bar stands beside the content.
final class TopScrollView: NSScrollView {
    private let contentWidth: CGFloat
    private lazy var width = widthAnchor.constraint(equalToConstant: contentWidth)

    init(content: NSView, width contentWidth: CGFloat) {
        self.contentWidth = contentWidth
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        drawsBackground = false
        hasVerticalScroller = true
        autohidesScrollers = true
        let clip = TopClipView()
        clip.drawsBackground = false
        contentView = clip
        content.translatesAutoresizingMaskIntoConstraints = false
        documentView = content
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            content.topAnchor.constraint(equalTo: clip.topAnchor),
            content.widthAnchor.constraint(equalToConstant: contentWidth),
            width,
        ])
        makeRoomForBar()
        NotificationCenter.default.addObserver(
            self, selector: #selector(makeRoomForBar),
            name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @objc private func makeRoomForBar() {
        let isBeside = NSScroller.preferredScrollerStyle == .legacy
        width.constant =
            contentWidth
            + (isBeside ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0)
    }
}

/// A clip view that keeps content lower than itself at the top, not at the bottom.
private final class TopClipView: NSClipView {
    override var isFlipped: Bool { true }
}
