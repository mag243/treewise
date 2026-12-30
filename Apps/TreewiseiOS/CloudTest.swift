import Foundation
import Observation
import TreewiseCore
import UIKit

/// The measurement of a cloud drive in a test version (plan M25): how long a whole reading
/// takes, whether more folders at a time make it shorter, and which changes made elsewhere
/// iOS tells. The report names the folders that are slow and the items that changed. It goes on
/// while Settings is closed.
@MainActor
@Observable
final class CloudTest {
    static let shared = CloudTest()

    /// How many folders at a time, in this order; the first number again at the end tells
    /// what the provider's own cache gains.
    private static let widths = [6, 12, 24, 6]
    private static let usualWidth = FolderCatalog.width
    /// The most lines on changes heard, as a provider may tell many.
    private static let mostEvents = 200
    /// How many of the slowest folders the report has.
    private static let shownSlowest = 3

    /// A line of the report, with the folder or item it is about.
    struct Line {
        let text: String
        var path: String?
    }

    enum Activity { case idle, scanning, listening, comparing, steps }

    /// Whom iOS is to tell of changes: a presenter of the drive, or one of each folder too.
    enum Scope: String, CaseIterable, Identifiable {
        case drive = "The drive"
        case everyFolder = "Every folder"
        var id: Self { self }
    }

    private(set) var activity = Activity.idle
    private(set) var report: [Line] = []
    /// How many folders the reading under way has read.
    private(set) var count = 0
    private var work: Task<Void, Never>?
    private var before: DriveScan?
    private var drives: [FileItem.ID] = []
    private var heard: [CloudTestListener.Event] = []
    private var listeners: [CloudTestListener] = []
    private var listeningSince = ContinuousClock.now
    private var leftTheFront = false

    /// The report, as it shows and for the clipboard.
    var text: String {
        let lines = report.map { line in
            line.path.map { "\(line.text)\n    \($0)" } ?? line.text
        }
        return ([Self.heading] + lines).joined(separator: "\n")
    }

    private static var heading: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let device = UIDevice.current
        return "Cloud test, build \(build), \(device.model), \(device.systemVersion)"
    }

    // MARK: - Speed

    /// Reads the whole drive once as the app's own list does, however new that list is.
    func measure(_ list: CloudCatalogs.List, includesHidden: Bool) {
        begin(.scanning) { [self] in
            await readAsTheApp(list, includesHidden: includesHidden)
            finish()
        }
    }

    /// Reads the whole drive by each of `widths`.
    func compareWidths(_ list: CloudCatalogs.List, includesHidden: Bool) {
        begin(.scanning) { [self] in
            for width in Self.widths where !Task.isCancelled {
                _ = await scan(list, width: width, includesHidden: includesHidden)
            }
            finish()
        }
    }

    /// A new list, apart from the one the app keeps, which reads every folder.
    private func readAsTheApp(_ list: CloudCatalogs.List, includesHidden: Bool) async {
        count = 0
        leftTheFront = false
        let catalog = FolderCatalog(root: list.catalog.root, read: list.read)
        let started = ContinuousClock.now
        for await _ in catalog.results(
            below: list.catalog.root, includesHidden: includesHidden, fits: { _ in false })
        { count = await catalog.progress.folders }
        let time = ContinuousClock.now - started
        add(
            "Drive \(number(of: list)), whole: \(await catalog.progress.folders) folders"
                + " in \(Self.seconds(time))")
    }

    private func scan(
        _ list: CloudCatalogs.List, width: Int, includesHidden: Bool
    ) async -> DriveScan {
        count = 0
        leftTheFront = false
        let scan = await DriveScan.run(
            root: list.catalog.root, width: width, includesHidden: includesHidden,
            read: list.read, progress: { [weak self] in await self?.show($0) })
        add(
            "Drive \(number(of: list)), \(width) at a time: \(scan.folders) folders, \(scan.items) items,"
                + " \(scan.failures) failed, in \(Self.seconds(scan.duration));"
                + " one folder: middle \(Self.seconds(scan.medianReading)),"
                + " most read after \(Self.seconds(scan.mostReadAfter)),"
                + " together \(Self.seconds(scan.readingInAll))")
        for reading in scan.slowest(Self.shownSlowest) {
            add(
                "  slow: depth \(Self.depth(of: reading.folder.rawValue, below: list.catalog.root)),"
                    + " \(reading.items) items, began at \(Self.seconds(reading.start)),"
                    + " took \(Self.seconds(reading.time))",
                about: Self.path(of: reading.folder.rawValue, below: list.catalog.root))
        }
        return scan
    }

    /// Reads the slowest folders again, one at a time: their names alone, as a listing asks
    /// the system, and then all Treewise shows of them. It tells the provider's time from the
    /// time the items take.
    func explain(_ list: CloudCatalogs.List, includesHidden: Bool) {
        begin(.scanning) { [self] in
            let scan = await scan(list, width: Self.usualWidth, includesHidden: includesHidden)
            for reading in scan.slowest(Self.shownSlowest) where !Task.isCancelled {
                let folder = URL(fileURLWithPath: reading.folder.rawValue, isDirectory: true)
                let names = await Self.time {
                    _ = try? FileManager.default.contentsOfDirectory(atPath: folder.path)
                }
                let all = await Self.time { _ = try? await list.read(reading.folder) }
                add(
                    "  again, \(reading.items) items: names alone \(Self.seconds(names)),"
                        + " all \(Self.seconds(all))",
                    about: Self.path(of: reading.folder.rawValue, below: list.catalog.root))
            }
            finish()
        }
    }

    // MARK: - Packages

    /// How long a copy gets to appear after each step; none in a UI test.
    private static let copyAppears: Duration = TestRun.current == nil ? .seconds(12) : .zero

    /// Reads the folder the user made for it in steps, to find which one makes copies.
    func findWhatCopies(_ list: CloudCatalogs.List) {
        let name = CloudPackageTest.folderName
        let root = URL(fileURLWithPath: list.catalog.root.rawValue, isDirectory: true)
        let folder = root.appendingPathComponent(name, isDirectory: true)
        count = 0
        begin(.steps) { [self] in
            // Off the main thread, as the provider may take seconds to answer.
            let there = await Task.detached { CloudPackageTest.names(in: folder) }.value
            guard !there.isEmpty else {
                add("Packages: make a folder “\(name)” at the top of the drive, with one package")
                return finish()
            }
            add("Packages: \(there.count) items in “\(name)”")
            let test = CloudPackageTest(folder: folder, wait: Self.copyAppears) {
                _ = try? await list.read(FileItem.ID(folder.path))
            }
            await test.run { [self] finding in
                count += 1
                add(
                    "  \(finding.step): \(Self.seconds(finding.time)), \(finding.new.count) new",
                    about: finding.new.isEmpty ? nil : finding.new.joined(separator: ", "))
            }
            add("Packages: done")
            finish()
        }
    }

    private nonisolated static func time(_ job: @Sendable () async -> Void) async -> Duration {
        await ContinuousClock().measure { await job() }
    }

    /// Which of the drives it is, in the order they were measured, as the report names none.
    private func number(of list: CloudCatalogs.List) -> Int {
        if !drives.contains(list.id) { drives.append(list.id) }
        return (drives.firstIndex(of: list.id) ?? 0) + 1
    }

    private func show(_ count: Int) { self.count = count }

    // MARK: - Changes

    /// Reads the drive once, to know its folders and to compare with, and then listens.
    func listen(to list: CloudCatalogs.List, scope: Scope, includesHidden: Bool) {
        let root = list.catalog.root
        heard = []
        listeningSince = .now
        // Before the reading, or a change made during it would count as not told.
        add(listenerOf: root, below: root)
        begin(.scanning) { [self] in
            let scan = await scan(list, width: Self.usualWidth, includesHidden: includesHidden)
            guard !Task.isCancelled else { return finish() }
            before = scan
            let folders = scope == .drive ? [] : scan.listings.keys.filter { $0 != root }
            for folder in folders { add(listenerOf: folder, below: root) }
            activity = .listening
            add("Listening to \(listeners.count) folders (\(scope.rawValue.lowercased()))")
        }
    }

    private func add(listenerOf folder: FileItem.ID, below root: FileItem.ID) {
        let listener = CloudTestListener(folder: folder) { [weak self] event in
            Task { @MainActor in self?.hear(event, below: root) }
        }
        listeners.append(listener)
        NSFileCoordinator.addFilePresenter(listener)
    }

    /// Ends listening, reads the drive again and says of each change found whether iOS had
    /// told it.
    func compare(_ list: CloudCatalogs.List, includesHidden: Bool) {
        let told = Set(heard.map(\.path))
        let count = heard.count
        stopListening()
        begin(.comparing) { [self] in
            let after = await scan(list, width: Self.usualWidth, includesHidden: includesHidden)
            guard let before, !Task.isCancelled else { return finish() }
            add("Heard \(count) changes")
            describe(after.new(since: before), "new", told: told, below: list.catalog.root)
            describe(before.new(since: after), "gone", told: told, below: list.catalog.root)
            finish()
        }
    }

    private func describe(
        _ items: Set<FileItem.ID>, _ word: String, told: Set<String>, below root: FileItem.ID
    ) {
        add("Really \(word): \(items.count)")
        for item in items.prefix(Self.mostEvents) {
            let path = CloudTestListener.plain(item.rawValue)
            let folder = (path as NSString).deletingLastPathComponent
            let answer =
                told.contains(path)
                ? "told" : told.contains(folder) ? "its folder told" : "NOT told"
            add(
                "  \(word), depth \(Self.depth(of: path, below: root)): \(answer)",
                about: Self.path(of: path, below: root))
        }
    }

    private func hear(_ event: CloudTestListener.Event, below root: FileItem.ID) {
        guard !listeners.isEmpty else { return }
        heard.append(event)
        guard heard.count <= Self.mostEvents else { return }
        add(
            "  +\(Self.seconds(event.time - listeningSince)): \(event.kind.rawValue),"
                + " depth \(Self.depth(of: event.path, below: root)),"
                + " told to depth \(Self.depth(of: event.listener, below: root))",
            about: Self.path(of: event.path, below: root))
    }

    /// The names from the drive down to `path`.
    private static func path(of path: String, below root: FileItem.ID) -> String {
        let depth = depth(of: path, below: root)
        guard depth > 0 else { return "the drive itself" }
        return CloudTestListener.plain(path).split(separator: "/").suffix(depth)
            .joined(separator: " › ")
    }

    private static func depth(of path: String, below root: FileItem.ID) -> Int {
        let own = CloudTestListener.plain(root.rawValue)
        return path.split(separator: "/").count - own.split(separator: "/").count
    }

    private func stopListening() {
        listeners.forEach(NSFileCoordinator.removeFilePresenter)
        listeners = []
    }

    // MARK: - Beginning and ending

    /// Stops what is under way; the report stays.
    func stop() {
        add("Stopped")
        stopListening()
        work?.cancel()
        if activity == .listening { finish() }
    }

    /// Stops listening while the app is in the background, as iOS asks (ADR 0120).
    func pause() {
        guard activity != .idle else { return }
        leftTheFront = true
        listeners.forEach(NSFileCoordinator.removeFilePresenter)
        add("The app left the front")
    }

    /// Listens again when the app is back.
    func resume() {
        guard activity != .idle, leftTheFront else { return }
        listeners.forEach(NSFileCoordinator.addFilePresenter)
        add("The app is back")
    }

    private func begin(_ activity: Activity, _ job: @escaping @MainActor () async -> Void) {
        self.activity = activity
        // A device that locks itself would stop the reading.
        UIApplication.shared.isIdleTimerDisabled = true
        work = Task { await job() }
    }

    private func finish() {
        activity = .idle
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func add(_ text: String, about path: String? = nil) {
        report.append(Line(text: text, path: path))
    }

    private static func seconds(_ time: Duration) -> String {
        time.formatted(
            .units(allowed: [.seconds], width: .narrow, fractionalPart: .show(length: 2)))
    }
}
