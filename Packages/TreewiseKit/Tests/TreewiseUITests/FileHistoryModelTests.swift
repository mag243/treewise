import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// One item's history, read in the background and in parts, stopped when closed, and read
/// again after the repository changes (ADR 0153).
@MainActor
@Suite struct FileHistoryModelTests {
    let history = ScriptedGitHistory()
    let watcher = ScriptedGitReader()
    let repository: GitRepository
    let subject: FileHistorySubject

    init() {
        repository = watcher.addRepository(at: "/work/tidepool", porcelain: "")
        subject = FileHistorySubject(
            repository: repository, path: "Sources/main.swift", isFolder: false,
            name: "main.swift")
    }

    private func model(limit: Int? = nil) -> FileHistoryModel {
        FileHistoryModel(
            subject: subject, reader: history, watcher: watcher, limit: limit, wait: {})
    }

    private static func commit(_ number: Int) -> GitCommit {
        GitCommit(
            id: "c\(number)", parents: ["c\(number - 1)"], author: "Test",
            email: "test@example.com", date: Date(timeIntervalSince1970: Double(number)),
            message: "Change \(number)", path: "Sources/main.swift", renamedFrom: nil)
    }

    private static func commits(_ numbers: ClosedRange<Int>) -> [GitCommit] {
        numbers.reversed().map(commit)
    }

    private static let edit = GitDiff(files: [
        GitFileDiff(path: "Sources/main.swift", change: .modified, isBinary: false, hunks: [])
    ])

    /// Lets the model's tasks run until `condition` holds, without waiting on a clock;
    /// false when it never does.
    private func settles(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<1_000 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }

    @Test func showsTheFirstCommitsWhileTheRestIsRead() async {
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })

        history.send(Self.commits(4...5))

        #expect(await settles { model.commits.map(\.id) == ["c5", "c4"] })
        #expect(model.isReading)
    }

    @Test func readsTheWholeHistoryPartByPart() async {
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })

        history.send(Self.commits(4...5))
        history.send(Self.commits(1...3))
        history.finish()

        #expect(await settles { !model.isReading })
        #expect(model.commits.map(\.id) == ["c5", "c4", "c3", "c2", "c1"])
    }

    @Test func isReadingFromTheStart() {
        let model = model()
        model.start()
        defer { model.stop() }

        #expect(model.isReading, "no empty history shows before git has run")
    }

    @Test func stoppingEndsTheReading() async {
        let model = model()
        model.start()
        #expect(await settles { history.running == 1 })

        model.stop()

        #expect(await settles { history.ended == 1 })
        #expect(!model.isReading)
    }

    @Test func aLimitedHistoryStopsReadingAtItsLimit() async {
        let model = model(limit: FileHistoryModel.recentCount)
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })

        history.send(Self.commits(2...5))

        #expect(await settles { history.ended == 1 })
        #expect(model.commits.map(\.id) == ["c5", "c4", "c3"])
        #expect(!model.isReading)
    }

    @Test func uncommittedChangesComeFirstAndAreChosen() async {
        history.setUncommitted(Self.edit)
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...2))

        #expect(await settles { model.commits.count == 2 })
        #expect(model.uncommitted == Self.edit)
        #expect(model.selection == .uncommitted)
        #expect(model.diff == Self.edit)
    }

    @Test func withoutUncommittedChangesTheNewestCommitIsChosen() async {
        history.setChanges(Self.edit, of: "c2")
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...2))

        #expect(await settles { model.diff == Self.edit })
        #expect(model.uncommitted == nil)
        #expect(model.selection == .commit("c2"))
    }

    @Test func choosingACommitReadsItsChangesWithinTheLimit() async {
        history.setChanges(Self.edit, of: "c1")
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...2))
        #expect(await settles { model.selection == .commit("c2") })

        model.selection = .commit("c1")

        #expect(await settles { model.diff == Self.edit })
        #expect(history.limits.last == FileHistoryModel.diffLimit)
    }

    @Test func changesReadForAnEarlierChoiceAreNotShown() async {
        let older = GitDiff(files: [
            GitFileDiff(path: "Sources/main.swift", change: .added, isBinary: false, hunks: [])
        ])
        history.setChanges(older, of: "c1")
        history.setChanges(Self.edit, of: "c2")
        history.hold("c1")
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...2))
        #expect(await settles { model.diff == Self.edit })

        model.selection = .commit("c1")
        #expect(await settles { history.isWaiting(for: "c1") })
        model.selection = .commit("c2")
        #expect(await settles { model.diff == Self.edit })
        let reads = history.limits.count
        history.release("c1")

        #expect(await settles { history.limits.count == reads + 1 })
        for _ in 0..<100 { await Task.yield() }
        #expect(model.diff == Self.edit)
    }

    @Test func showAllReadsTheWholeDiff() async {
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...1))
        #expect(await settles { model.selection == .commit("c1") && model.diff != nil })
        let reads = history.limits.count

        model.showAll()

        #expect(await settles { history.limits.count == reads + 1 })
        #expect(history.limits.last == .some(nil))
    }

    @Test func aFailedReadingIsShown() async {
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })

        history.finish(throwing: .unexpected("fatal: bad revision"))

        #expect(await settles { model.failure == .unexpected("fatal: bad revision") })
        #expect(!model.isReading)
    }

    @Test func uncommittedChangesThatCannotBeReadLeaveTheHistory() async {
        history.setUncommitted(GitDiff(), failure: .unexpected("fatal: bad revision 'HEAD'"))
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...1))
        history.finish()

        #expect(await settles { !model.isReading })
        #expect(model.commits.map(\.id) == ["c1"])
        #expect(model.uncommitted == nil)
        #expect(model.failure == nil)
    }

    @Test func aChangeInTheRepositoryReadsTheHistoryAgainKeepingWhatIsShown() async {
        let model = model()
        model.start()
        defer { model.stop() }
        #expect(await settles { history.running == 1 })
        history.send(Self.commits(1...2))
        history.finish()
        #expect(await settles { !model.isReading && history.running == 0 })
        #expect(await settles { watcher.watchedRepositories == [repository] })

        watcher.change(repository)

        #expect(await settles { history.started == 2 && history.running == 1 })
        history.send(Self.commits(2...3))
        #expect(model.commits.map(\.id) == ["c2", "c1"], "the shown commits stay until read")
        history.send(Self.commits(1...1))
        history.finish()
        #expect(await settles { model.commits.map(\.id) == ["c3", "c2", "c1"] })
    }

    @Test func stoppingStopsFollowingTheRepository() async {
        let model = model()
        model.start()
        #expect(await settles { watcher.watchedRepositories == [repository] })

        model.stop()

        #expect(await settles { watcher.watchedRepositories.isEmpty })
    }
}
