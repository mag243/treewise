import XCTest

/// The tour video for App Review (ADR 0179): a walk over the sample files in chapters, played
/// under a scheme that keeps XCTest's screen recording. The test attaches when it and the
/// walk started and ended, the screen's frame, the rests to keep whole, the moments to dim,
/// and the captions, titles and rings to lay over the recording, so
/// `tools/build.sh reviewvideo` can cut the walk out. `iosuitest` skips this class.
final class ReviewVideoTests: XCTestCase {
    static let timeout: TimeInterval = 10
    /// Making the sample files draws their photos, which takes longer than a tap's answer.
    static let makingTimeout: TimeInterval = 30
    /// The stillness at the walk's start.
    private static let still: TimeInterval = 1.5
    /// The pause after each step, long enough to see what it did.
    static let beat: TimeInterval = 0.7
    /// How long the walk points at something, or rests on a screen it only shows.
    static let reading: TimeInterval = 1.2
    /// How long a caption is read on the dimmed screen before its step starts: by its
    /// letters, and at least a moment.
    static let readingPerLetter: TimeInterval = 0.04
    static let leastReading: TimeInterval = 1.4
    /// How long a caption or a title takes to come and to go.
    static let fade: TimeInterval = 0.3
    /// How long the screen takes to turn dim, and to turn light again.
    static let dimming: TimeInterval = 0.6
    /// How long the video rests on a step's result.
    static let resultTime: TimeInterval = 1.8
    /// How long a chapter's title shows.
    static let titleTime: TimeInterval = 1.6
    /// The title the video ends on, and how long it shows.
    static let closing = "End of the tour"
    static let closingTime: TimeInterval = 3
    /// How long a ring shows before the finger touches, the pause XCUITest's event starts
    /// with (ADR 0115), and after it.
    static let ringLead: TimeInterval = QuiescenceShortcut.pause
    static let ringTrail: TimeInterval = 0.3
    /// How long a finger rests on an item before it drags it, and on the target before it
    /// lifts, so iPadOS starts a drag and not a menu.
    static let dragRest: TimeInterval = 1
    /// How long a finger rests on an item for its menu.
    static let hold: TimeInterval = 1

    /// When the test, and with it XCTest's screen recording, started.
    private var testStart: TimeInterval = 0

    override func setUp() async throws {
        continueAfterFailure = false
        testStart = Date().timeIntervalSince1970
        await MainActor.run {
            XCUIDevice.shared.orientation = .landscapeLeft
            XCUIDevice.shared.appearance = .dark
        }
    }

    /// The simulator is light again for the tests after this one, when the walk fails too.
    override func tearDown() async throws {
        await MainActor.run { XCUIDevice.shared.appearance = .light }
    }

    // MARK: - The walk

    /// The walk being recorded: when it started, the screen's frame, and what is laid over
    /// it.
    final class Walk {
        let app: XCUIApplication
        let start: TimeInterval
        let frame: CGRect
        var overlays: [Overlay] = []
        /// The caption shown now, until the next one or the walk's end.
        var caption: Overlay?
        /// The rests the cut keeps whole, each from its start to its end.
        var holds: [[TimeInterval]] = []
        /// The moments the cut turns the screen dim, each from its start to its end.
        var dims: [[TimeInterval]] = []

        init(app: XCUIApplication, start: TimeInterval, frame: CGRect) {
            self.app = app
            self.start = start
            self.frame = frame
        }
    }

    /// A picture laid over the video from `start` to `end`, at `rect` on the screen, in
    /// points from its top left. It comes and goes in `fade` seconds.
    struct Overlay {
        let picture: Data
        let start: TimeInterval
        var end: TimeInterval?
        let rect: CGRect
        var fade: TimeInterval = 0
    }

    /// Starts Treewise without locations, as on a device without files, and notes the
    /// walk's start and the screen's frame.
    @MainActor
    func begin() -> Walk {
        QuiescenceShortcut.installIfNeeded()
        let app = launch(
            state: UUID().uuidString, fixture: false, samplesInDocuments: true,
            dark: true)
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: Self.timeout))
        rest(Self.still)
        return Walk(app: app, start: now(), frame: window.frame)
    }

    /// Shows a chapter's title in the middle of the screen for a moment, once the screen
    /// is dim. The cut keeps the moment whole.
    @MainActor
    func chapter(_ text: String, in walk: Walk) {
        let start = dim(in: walk)
        let picture = ReviewVideoPictures.title(text)
        let shown = now()
        walk.overlays.append(
            Overlay(
                picture: picture.png, start: shown, end: shown + Self.titleTime,
                rect: Self.middle(of: walk.frame, for: picture), fade: Self.fade))
        rest(Self.titleTime)
        light(from: start, in: walk)
    }

    /// Ends the video on the dim screen with a title that says so, which stays to the
    /// last frame.
    @MainActor
    private func close(_ walk: Walk) {
        let start = dim(in: walk)
        let picture = ReviewVideoPictures.title(Self.closing)
        let shown = now()
        walk.overlays.append(
            Overlay(
                picture: picture.png, start: shown,
                end: shown + Self.closingTime + Self.fade,
                rect: Self.middle(of: walk.frame, for: picture), fade: Self.fade))
        rest(Self.closingTime)
        light(from: start, in: walk)
    }

    private static func middle(
        of frame: CGRect, for picture: ReviewVideoPictures.Picture
    ) -> CGRect {
        CGRect(
            x: frame.midX - picture.size.width / 2, y: frame.midY - picture.size.height / 2,
            width: picture.size.width, height: picture.size.height)
    }

    /// Shows `text` at the foot of the screen until the next caption. The screen turns dim
    /// first; then the caption comes and is read while nothing happens, for as long as its
    /// length takes; then the screen turns light and its step plays: read first, then
    /// watched, in one place.
    @MainActor
    func caption(_ text: String, in walk: Walk) {
        let start = dim(in: walk)
        let picture = ReviewVideoPictures.caption(text)
        walk.caption = Overlay(
            picture: picture.png, start: now(),
            rect: CGRect(
                x: walk.frame.midX - picture.size.width / 2,
                y: walk.frame.maxY - picture.size.height - ReviewVideoPictures.captionMargin,
                width: picture.size.width, height: picture.size.height),
            fade: Self.fade)
        rest(max(Self.leastReading, Double(text.count) * Self.readingPerLetter))
        light(from: start, in: walk)
        rest(Self.dimming)
    }

    /// Starts a dim moment: the caption that shows goes while the screen turns dim, which
    /// this waits for unless the moment before left the screen dim. Returns its start.
    @MainActor
    private func dim(in walk: Walk) -> TimeInterval {
        let start = now()
        if var caption = walk.caption {
            caption.end = start + Self.fade
            walk.overlays.append(caption)
            walk.caption = nil
        }
        if let last = walk.dims.last, start - last[1] < Self.fade { return start }
        rest(Self.dimming)
        return start
    }

    /// Ends the dim moment that started at `start`: the screen turns light from now, which
    /// the cut keeps whole too.
    private func light(from start: TimeInterval, in walk: Walk) {
        let end = now() + Self.dimming
        walk.holds.append([start, end])
        walk.dims.append([start, end])
    }

    /// Shows a ring around the middle of `element` from now, while a finger that touches
    /// it after the event's own pause stays for `duration`.
    @MainActor
    func ring(on element: XCUIElement, for duration: TimeInterval = 0, in walk: Walk) {
        let picture = ReviewVideoPictures.ring()
        let frame = element.frame
        let start = now()
        walk.overlays.append(
            Overlay(
                picture: picture.png, start: start,
                end: start + Self.ringLead + duration + Self.ringTrail,
                rect: CGRect(
                    x: frame.midX - picture.size.width / 2,
                    y: frame.midY - picture.size.height / 2,
                    width: picture.size.width, height: picture.size.height)))
    }

    /// Taps `element` with a ring where the finger touches.
    @MainActor
    func tap(_ element: XCUIElement, _ what: String = "", in walk: Walk) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.timeout), what)
        ring(on: element, in: walk)
        element.tap()
        pause()
    }

    /// Rests a finger on `element` until its menu shows, with a ring.
    @MainActor
    func touchAndHold(_ element: XCUIElement, _ what: String = "", in walk: Walk) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.timeout), what)
        ring(on: element, for: Self.hold, in: walk)
        element.press(forDuration: Self.hold)
        pause()
    }

    /// Points at `element` with a ring, without touching it.
    @MainActor
    func point(at element: XCUIElement, _ what: String = "", in walk: Walk) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.timeout), what)
        let start = now()
        ring(on: element, for: Self.reading, in: walk)
        rest(Self.reading)
        walk.holds.append([start, now()])
    }

    /// Rests on a step's result, with a ring on `element` when that is what appeared. The
    /// cut keeps this rest whole.
    @MainActor
    func show(_ element: XCUIElement? = nil, in walk: Walk) {
        let start = now()
        if let element {
            ring(on: element, for: Self.resultTime - Self.ringLead - Self.ringTrail, in: walk)
        }
        rest(Self.resultTime)
        walk.holds.append([start, now()])
    }

    /// Drags `item` onto `target` as a person does, with a ring where the finger picks it
    /// up.
    @MainActor
    func drag(_ item: XCUIElement, onto target: XCUIElement, in walk: Walk) {
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout))
        ring(on: item, for: Self.dragRest, in: walk)
        item.press(
            forDuration: Self.dragRest, thenDragTo: target, withVelocity: .slow,
            thenHoldForDuration: Self.dragRest)
        pause()
    }

    /// Types `text` into the field that has the keyboard.
    @MainActor
    func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        field.typeText(text)
        pause()
    }

    /// Ends the walk with its closing title and attaches its times, frame and overlays.
    @MainActor
    func end(_ walk: Walk) {
        rest(Self.beat)
        close(walk)
        let end = now()
        var overlays: [[String: Any]] = []
        for (index, overlay) in walk.overlays.enumerated() {
            let name = "demooverlay-tour-\(index)"
            keep(overlay.picture, type: "public.png", as: name)
            overlays.append([
                "name": name, "start": overlay.start, "end": overlay.end ?? end,
                "rect": Self.numbers(overlay.rect), "fade": overlay.fade,
            ])
        }
        let mark: [String: Any] = [
            "scene": "tour", "testStart": testStart, "start": walk.start, "end": end,
            "frame": Self.numbers(walk.frame), "overlays": overlays,
            "screenWidth": walk.frame.width, "holds": walk.holds, "dims": walk.dims,
            "dimFade": Self.dimming,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: mark) else {
            XCTFail("the walk's mark")
            return
        }
        keep(data, type: "public.json", as: "demovideo-tour")
    }

    private func keep(_ data: Data, type: String, as name: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: type)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private static func numbers(_ rect: CGRect) -> [CGFloat] {
        [rect.minX, rect.minY, rect.width, rect.height]
    }

    private func now() -> TimeInterval { Date().timeIntervalSince1970 }

    func pause() { rest(Self.beat) }

    /// Waits a fixed time: a video's rhythm, not a condition to wait for.
    func rest(_ duration: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "rest")], timeout: duration)
    }

    // MARK: - The tour

    @MainActor
    func testTour() {
        let walk = begin()
        starting(walk)
        browsing(walk)
        viewing(walk)
        files(walk)
        names(walk)
        templatesAndSettings(walk)
        end(walk)
    }
}
