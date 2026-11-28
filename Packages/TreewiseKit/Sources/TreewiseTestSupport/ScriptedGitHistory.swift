import Foundation
import Synchronization
import TreewiseCore

/// A history reader whose commits a test hands out part by part, and whose diffs it sets
/// by hand; it records each reading and when it ended.
public final class ScriptedGitHistory: GitHistoryReading {
    private typealias Continuation = AsyncThrowingStream<[GitCommit], any Error>.Continuation

    private struct Script {
        var running: [UUID: Continuation] = [:]
        var started = 0
        var ended = 0
        var changes: [String: GitDiff] = [:]
        var uncommitted = GitDiff()
        var uncommittedFailure: FileSystemError?
        var limits: [Int?] = []
        var held: Set<GitCommit.ID> = []
        var waiting: [GitCommit.ID: [CheckedContinuation<Void, Never>]] = [:]
    }

    private let script = Mutex(Script())

    /// Creates a reader that reads nothing until the test hands it out.
    public init() {}

    /// How many readings of a history started.
    public var started: Int { script.withLock { $0.started } }

    /// How many readings of a history ended, read whole, failed or stopped by the reader.
    public var ended: Int { script.withLock { $0.ended } }

    /// How many readings of a history go on.
    public var running: Int { script.withLock { $0.running.count } }

    /// The limits the diffs were read with, in order.
    public var limits: [Int?] { script.withLock { $0.limits } }

    /// Hands `commits` to every reading going on, as one part.
    public func send(_ commits: [GitCommit]) {
        let running = script.withLock { Array($0.running.values) }
        for continuation in running { continuation.yield(commits) }
    }

    /// Ends every reading going on: read whole, or failing with `error`.
    public func finish(throwing error: FileSystemError? = nil) {
        let running = script.withLock { Array($0.running.values) }
        for continuation in running { continuation.finish(throwing: error) }
    }

    /// Sets the changes `commit` made, which `changes(of:in:repository:limit:)` gives.
    public func setChanges(_ diff: GitDiff, of commit: GitCommit.ID) {
        script.withLock { $0.changes[commit] = diff }
    }

    /// Sets what the item holds on disk against its last commit; `failure` makes reading
    /// it fail, as in a repository without commits.
    public func setUncommitted(_ diff: GitDiff, failure: FileSystemError? = nil) {
        script.withLock {
            $0.uncommitted = diff
            $0.uncommittedFailure = failure
        }
    }

    /// Holds back the changes of `commit` until `release(_:)`, as a slow git would.
    public func hold(_ commit: GitCommit.ID) {
        script.withLock { _ = $0.held.insert(commit) }
    }

    /// Gives the changes of `commit` held back to whoever asked for them.
    public func release(_ commit: GitCommit.ID) {
        let waiting = script.withLock {
            $0.held.remove(commit)
            return $0.waiting.removeValue(forKey: commit) ?? []
        }
        for continuation in waiting { continuation.resume() }
    }

    /// Whether someone waits for the changes of `commit` held back.
    public func isWaiting(for commit: GitCommit.ID) -> Bool {
        script.withLock { !($0.waiting[commit] ?? []).isEmpty }
    }

    public func history(of path: String, isFolder: Bool, in repository: GitRepository)
        -> AsyncThrowingStream<[GitCommit], any Error>
    {
        let (stream, continuation) = AsyncThrowingStream<[GitCommit], any Error>.makeStream()
        let id = UUID()
        continuation.onTermination = { [weak self] _ in
            self?.script.withLock {
                $0.running[id] = nil
                $0.ended += 1
            }
        }
        script.withLock {
            $0.running[id] = continuation
            $0.started += 1
        }
        return stream
    }

    public func changes(
        of path: String, in commit: GitCommit, repository: GitRepository, limit: Int?
    ) async throws -> GitDiff {
        await withCheckedContinuation { continuation in
            let isHeld = script.withLock {
                guard $0.held.contains(commit.id) else { return false }
                $0.waiting[commit.id, default: []].append(continuation)
                return true
            }
            if !isHeld { continuation.resume() }
        }
        return script.withLock {
            $0.limits.append(limit)
            return $0.changes[commit.id] ?? GitDiff()
        }
    }

    public func uncommittedChanges(of path: String, in repository: GitRepository, limit: Int?)
        async throws -> GitDiff
    {
        let (diff, failure) = script.withLock {
            $0.limits.append(limit)
            return ($0.uncommitted, $0.uncommittedFailure)
        }
        if let failure { throw failure }
        return diff
    }
}
