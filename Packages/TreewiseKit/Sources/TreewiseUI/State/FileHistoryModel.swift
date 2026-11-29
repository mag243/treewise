import Foundation
import Observation
import TreewiseCore

/// One item's history (ADR 0153): its commits, newest first, what is not committed yet,
/// and the changes of the one chosen. It reads in the background: the first commits show
/// while git reads on, and after the repository changes it reads again, keeping what it
/// shows until the new reading is whole. Stopped, as when its window closes, git stops.
@MainActor
@Observable
public final class FileHistoryModel {
    /// The most bytes of a diff read at first; Show All reads the rest.
    public static let diffLimit = 512 * 1_024
    /// The commits the details pane shows.
    public static let recentCount = 3

    /// The item whose history this is.
    public let subject: FileHistorySubject
    /// The commits read so far, newest first.
    public private(set) var commits: [GitCommit] = []
    /// Whether git is reading the history.
    public private(set) var isReading = false
    /// Why the history could not be read; `nil` when it could.
    public private(set) var failure: FileSystemError?
    /// What the item holds on disk against its last commit; `nil` when it holds nothing
    /// else, or that could not be read.
    public private(set) var uncommitted: GitDiff?
    /// What the changes shown are of; at first the uncommitted ones when there are any,
    /// otherwise the newest commit.
    public var selection: FileHistorySelection? {
        didSet {
            if selection != oldValue { readDiff(limit: Self.diffLimit) }
        }
    }
    /// The changes of the selection, once read; `nil` while they are read or could not be.
    public private(set) var diff: GitDiff?

    @ObservationIgnored private let reader: any GitHistoryReading
    @ObservationIgnored private let watcher: (any GitStatusReading)?
    @ObservationIgnored private let limit: Int?
    @ObservationIgnored private let wait: @Sendable () async -> Void
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var isRequested = false
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var diffReading: Task<Void, Never>?
    /// Counts the diffs asked for, so one that comes after another was asked for is
    /// dropped.
    @ObservationIgnored private var diffGeneration = 0
    @ObservationIgnored private var hasRead = false

    /// A history of `subject` read with `reader`, read again after `watcher` reports a
    /// change and `wait` has passed; `limit` ends it at that many commits, as in the
    /// details pane.
    public init(
        subject: FileHistorySubject, reader: any GitHistoryReading,
        watcher: (any GitStatusReading)?, limit: Int? = nil,
        wait: @escaping @Sendable () async -> Void = {
            try? await Task.sleep(for: GitStatusModel.pause)
        }
    ) {
        self.subject = subject
        self.reader = reader
        self.watcher = watcher
        self.limit = limit
        self.wait = wait
    }

    /// Reads the history and follows the repository's changes until `stop()`.
    public func start() {
        guard following == nil else { return }
        // Reading from now on, so nothing says there are no commits before git has run.
        isReading = true
        requestReading()
        guard let watcher else { return }
        let changes = watcher.changes(of: subject.repository)
        following = Task { [weak self, wait] in
            for await _ in changes {
                await wait()
                guard !Task.isCancelled else { return }
                self?.requestReading()
            }
        }
    }

    /// Stops reading and following; what was read stays.
    public func stop() {
        for task in [reading, following, diffReading] { task?.cancel() }
        reading = nil
        following = nil
        diffReading = nil
        isRequested = false
        isReading = false
    }

    /// Reads the selection's changes whole, past `diffLimit`.
    public func showAll() {
        readDiff(limit: nil)
    }

    /// Reads now, or once more after the reading going on.
    private func requestReading() {
        isRequested = true
        guard reading == nil else { return }
        reading = Task { [weak self] in
            while let self, self.isRequested, !Task.isCancelled {
                self.isRequested = false
                await self.read()
            }
            if !Task.isCancelled { self?.reading = nil }
        }
    }

    private func read() async {
        isReading = true
        defer { isReading = false }
        let isFirst = !hasRead
        uncommitted = await readUncommitted()
        if isFirst, uncommitted != nil { selection = .uncommitted }
        var found: [GitCommit] = []
        do {
            for try await part in reader.history(
                of: subject.path, isFolder: subject.isFolder, in: subject.repository)
            {
                found += part
                if let limit, found.count >= limit { break }
                if isFirst { show(found) }
            }
        } catch {
            guard !Task.isCancelled else { return }
            failure = error as? FileSystemError ?? .unexpected(error.localizedDescription)
            return
        }
        guard !Task.isCancelled else { return }
        hasRead = true
        failure = nil
        show(limit.map { Array(found.prefix($0)) } ?? found)
        if !isFirst { keepSelection() }
    }

    /// Shows `found` and, when nothing is chosen yet, chooses the newest commit.
    private func show(_ found: [GitCommit]) {
        commits = found
        if selection == nil, let newest = found.first { selection = .commit(newest.id) }
    }

    /// Keeps the selection after the history is read again, its changes read again, or
    /// chooses anew when what it chose is gone.
    private func keepSelection() {
        let kept: Bool
        switch selection {
        case .uncommitted: kept = uncommitted != nil
        case .commit(let id): kept = commits.contains { $0.id == id }
        case nil: kept = false
        }
        guard kept else {
            selection = uncommitted != nil ? .uncommitted : commits.first.map { .commit($0.id) }
            return
        }
        readDiff(limit: Self.diffLimit)
    }

    private func readUncommitted() async -> GitDiff? {
        let diff = try? await reader.uncommittedChanges(
            of: subject.path, in: subject.repository, limit: Self.diffLimit)
        return diff.flatMap { $0.files.isEmpty ? nil : $0 }
    }

    /// Reads the selection's changes, up to `limit` bytes; the uncommitted ones read with
    /// the history are used as they are.
    private func readDiff(limit: Int?) {
        diffReading?.cancel()
        diffGeneration += 1
        let generation = diffGeneration
        diff = nil
        switch selection {
        case nil:
            return
        case .uncommitted where limit == Self.diffLimit:
            diff = uncommitted
        case .uncommitted:
            diffReading = Task { [weak self, reader, subject] in
                let diff = try? await reader.uncommittedChanges(
                    of: subject.path, in: subject.repository, limit: limit)
                self?.showDiff(diff, generation)
            }
        case .commit(let id):
            guard let commit = commits.first(where: { $0.id == id }) else { return }
            diffReading = Task { [weak self, reader, subject] in
                let diff = try? await reader.changes(
                    of: subject.path, in: commit, repository: subject.repository, limit: limit)
                self?.showDiff(diff, generation)
            }
        }
    }

    /// Shows a diff read, unless another was asked for since.
    private func showDiff(_ read: GitDiff?, _ generation: Int) {
        guard generation == diffGeneration, !Task.isCancelled else { return }
        diff = read
    }
}
