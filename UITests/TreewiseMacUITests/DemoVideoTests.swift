import AppKit
import XCTest

/// The scenes of the demo videos (ADR 0158): each test plays a scene on the sandbox
/// volumes under a scheme that keeps XCTest's screen recording, and attaches when the test
/// and the scene started and ended, where its window was, and the captions and pictures to
/// lay over it, so `tools/build.sh demovideos` can cut the scene out. The scenes use
/// visible controls, as a shortcut does not show on video. `ci` and `apptest` skip this
/// class.
final class DemoVideoTests: XCTestCase {
    static let timeout: TimeInterval = 10
    /// The size of the window's content, as on the screenshots (ADR 0041).
    private static let windowSize = "1280x800"
    /// A taller window, for a scene that opens a window of its own inside it.
    static let tallWindowSize = "1280x860"
    /// The stillness at a scene's start and end, wider than the recording's few tenths of
    /// a second of delay after the test starts.
    private static let still: TimeInterval = 1.5
    /// The pause after each step, long enough to see what it did.
    static let beat: TimeInterval = 0.5
    /// How long a drag holds the item before it moves.
    static let dragPress: TimeInterval = 0.3
    /// How long a drag holds over its target before it drops, so the badge shows.
    static let dragHold: TimeInterval = 0.8

    /// When the test, and with it XCTest's screen recording, started.
    private var testStart: TimeInterval = 0

    override func setUpWithError() throws {
        testStart = Date().timeIntervalSince1970
    }

    @MainActor func testExplorerLight() throws { try explorer(dark: false) }
    @MainActor func testExplorerDark() throws { try explorer(dark: true) }
    @MainActor func testGitLight() throws { try git(dark: false) }
    @MainActor func testGitDark() throws { try git(dark: true) }
    @MainActor func testCommandsLight() throws { try commands(dark: false) }
    @MainActor func testCommandsDark() throws { try commands(dark: true) }
    @MainActor func testNamesLight() throws { try names(dark: false) }
    @MainActor func testNamesDark() throws { try names(dark: true) }

    // MARK: - A scene

    /// A scene being recorded: its name, when it started, the part of the screen it shows,
    /// and what is laid over it.
    final class Scene {
        let name: String
        let start: TimeInterval
        var frame: CGRect
        var overlays: [Overlay] = []
        /// The caption shown now, until the next one or the scene's end.
        var caption: Overlay?

        init(name: String, start: TimeInterval, frame: CGRect) {
            self.name = name
            self.start = start
            self.frame = frame
        }

        func include(_ other: CGRect) { frame = frame.union(other) }
    }

    /// A picture laid over the video from `start` to `end`, at `rect` on the screen, in
    /// points from its top left.
    struct Overlay {
        let picture: Data
        let start: TimeInterval
        var end: TimeInterval?
        let rect: CGRect
    }

    /// Lets the window settle and notes the scene's start and the window's frame.
    @MainActor
    func begin(_ name: String, dark: Bool, window: XCUIElement) -> Scene {
        rest(Self.still)
        return Scene(
            name: name + (dark ? "-dark" : "-light"), start: now(), frame: window.frame)
    }

    /// Shows `text` at the foot of the scene's window until the next caption.
    @MainActor
    func caption(_ text: String, in scene: Scene) {
        endCaption(in: scene)
        let picture = DemoPictures.caption(text)
        let rect = CGRect(
            x: scene.frame.midX - picture.size.width / 2,
            y: scene.frame.maxY - picture.size.height - DemoPictures.captionMargin,
            width: picture.size.width, height: picture.size.height)
        scene.caption = Overlay(picture: picture.png, start: now(), rect: rect)
    }

    /// Lays `picture` over the scene from now to its end, its top left at `origin`.
    @MainActor
    func show(_ picture: DemoPictures.Picture, at origin: CGPoint, in scene: Scene) {
        scene.overlays.append(
            Overlay(
                picture: picture.png, start: now(),
                rect: CGRect(origin: origin, size: picture.size)))
    }

    private func endCaption(in scene: Scene) {
        guard var caption = scene.caption else { return }
        caption.end = now()
        scene.overlays.append(caption)
        scene.caption = nil
    }

    /// Ends a scene with a still moment and attaches its times, frame and overlays.
    @MainActor
    func end(_ scene: Scene) {
        rest(Self.still)
        endCaption(in: scene)
        let end = now()
        var overlays: [[String: Any]] = []
        for (index, overlay) in scene.overlays.enumerated() {
            let name = "demooverlay-\(scene.name)-\(index)"
            keep(overlay.picture, type: "public.png", as: name)
            overlays.append([
                "name": name, "start": overlay.start, "end": overlay.end ?? end,
                "rect": Self.numbers(overlay.rect),
            ])
        }
        let mark: [String: Any] = [
            "scene": scene.name, "testStart": testStart, "start": scene.start, "end": end,
            "frame": Self.numbers(scene.frame), "overlays": overlays,
            "screenWidth": NSScreen.screens.first?.frame.width ?? 0,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: mark) else {
            XCTFail("the scene's mark")
            return
        }
        keep(data, type: "public.json", as: "demovideo-" + scene.name)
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

    /// Starts Treewise on the sandbox volumes with the default settings, in English;
    /// `noting` notes the user's commands instead of running them in a terminal.
    @MainActor
    func launch(dark: Bool, size: String = windowSize, noting: Bool = false) throws
        -> XCUIApplication
    {
        guard let sandbox = ProcessInfo.processInfo.environment["TREEWISE_SANDBOX"] else {
            throw XCTSkip("Run with tools/build.sh demovideos, which attaches the sandbox.")
        }
        let app = XCUIApplication()
        app.launchArguments = [
            "-TreewiseSandbox", sandbox, "-TreewiseFreshSettings", "YES",
            "-TreewiseWindowSize", size, "-ApplePersistenceIgnoreState", "YES",
            "-TreewiseAppearance", dark ? "dark" : "light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        if noting {
            // The runner's own temporary folder, which the app may write to as the UI
            // tests' roots are there too.
            let log = FileManager.default.temporaryDirectory.appendingPathComponent(
                "demovideo-commands.log")
            app.launchArguments += ["-TreewiseCommandLog", log.path]
        }
        app.launch()
        XCTAssertTrue(app.tables.firstMatch.waitForExistence(timeout: Self.timeout))
        return app
    }
}
