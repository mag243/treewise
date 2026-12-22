import Foundation
import Synchronization
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseFileSystem

/// Reading a folder Treewise learns from, and again only what changed (ADR 0189).
@Suite struct SmartFilingLearnerTests {
    private let root: TempDirectory
    private let host = ScriptedModuleHost(modules: [], answers: [:])
    private let store: SmartFilingStore
    private let capabilities = SmartFilingCapabilities(
        contentTypes: ["public.plain-text"], neededContent: [.text, .pictureText],
        contentPages: 3, version: 1)

    init() throws {
        root = try TempDirectory()
        store = SmartFilingStore(directory: root.url("private"))
        // It answers with what it was given, so a test sees what came through.
        host.smartFiling.setRecord { request in
            SmartFilingRecord(
                data: Data((request.content.text ?? "").utf8),
                saysSomething: request.content.text?.isEmpty == false)
        }
        host.smartFiling.setLearned { lesson in
            SmartFilingLearned(
                memory: SmartFilingMemory(
                    data: (lesson.memory?.data ?? Data()) + Data("\(lesson.added.count);".utf8)),
                report: lesson.isLast ? SmartFilingReport(folders: [], mixups: [], copies: []) : nil
            )
        }
    }

    private func makeFile(_ path: String, _ contents: String = "text") throws {
        try root.makeFolder("Docs/" + (path as NSString).deletingLastPathComponent)
        try root.makeFile("Docs/" + path, contents: contents)
    }

    private func learn(_ source: SmartFilingSource = SmartFilingSource()) async throws
        -> SmartFilingKnowledge
    {
        let fileSystem = LocalFileSystem()
        let learner = SmartFilingLearner(
            reader: SmartFilingReader(
                host: host, addOnID: "smartFiling", capabilities: capabilities),
            store: store,
            trees: SmartFilingTreeReader(
                fileSystem: fileSystem, contentTypes: capabilities.contentTypes),
            fileSystem: fileSystem)
        return try await learner.learn(
            SmartFilingFolder(id: "A", path: root.url("Docs").path, source: source), licence: .none
        ).knowledge
    }

    @Test func readsEveryDocumentAndKeepsWhatWasLearned() async throws {
        try makeFile("2025/Tax/return.txt", "one")
        try makeFile("2025/Salary/payslip.txt", "two")
        let knowledge = try await learn()
        #expect(knowledge.isComplete)
        #expect(knowledge.files.count == 2)
        #expect(knowledge.report != nil)
        let added = try #require(host.smartFiling.lessons.first?.added)
        #expect(
            Set(added.map { $0.folders + [$0.name] }) == [
                ["2025", "Tax", "return"], ["2025", "Salary", "payslip"],
            ])
        #expect(host.smartFiling.lessons.first?.folderName == "Docs")
        #expect(await store.knowledge(ofFolder: "A", by: knowledge.addOn) == knowledge)
    }

    /// The add-on sees what a document says without its name or folder (ADR 0059), and
    /// without the user's own words, which would change a record that is kept.
    @Test func asksForRecordsByTheContentsAlone() async throws {
        try makeFile("2025/Tax/return.txt", "one")
        _ = try await learn()
        let request = try #require(host.smartFiling.requests.first)
        #expect(request.content.text == "one")
        #expect(request.content.pictureText == nil)
        #expect(request.recognition == RecognitionList())
        #expect(request.languages.isEmpty)
    }

    @Test func readsAgainOnlyWhatChanged() async throws {
        try makeFile("a.txt", "a")
        try makeFile("b.txt", "b")
        _ = try await learn()
        #expect(host.smartFiling.requests.count == 2)
        _ = try await learn()
        #expect(host.smartFiling.requests.count == 2)
        #expect(host.smartFiling.lessons.count == 1, "nothing changed, nothing to learn")
        try makeFile("b.txt", "longer now")
        _ = try await learn()
        #expect(host.smartFiling.requests.count == 3)
        #expect(host.smartFiling.lessons.last?.added.map(\.name) == ["b"])
        #expect(host.smartFiling.lessons.last?.memory != nil)
    }

    @Test func aDocumentMovedIsTaughtWithoutReadingIt() async throws {
        try makeFile("Old/a.txt", "a")
        let before = try await learn()
        try root.makeFolder("Docs/New")
        try FileManager.default.moveItem(
            at: root.url("Docs/Old/a.txt"), to: root.url("Docs/New/a.txt"))
        let after = try await learn()
        #expect(host.smartFiling.requests.count == 1)
        let moved = try #require(host.smartFiling.lessons.last?.added.first)
        #expect(moved.folders == ["New"])
        #expect(moved.record == nil)
        #expect(after.files.keys.sorted() == before.files.keys.sorted())
    }

    @Test func aDocumentThatIsGoneIsForgotten() async throws {
        try makeFile("a.txt", "a")
        try makeFile("b.txt", "b")
        let before = try await learn()
        let number = try #require(before.files.first { $0.value.name == "a.txt" }?.key)
        try FileManager.default.moveItem(at: root.url("Docs/a.txt"), to: root.url("a.txt"))
        let after = try await learn()
        #expect(host.smartFiling.lessons.last?.removed == [number])
        #expect(after.files.count == 1)
    }

    @Test func aFolderLeftOutIsForgotten() async throws {
        try makeFile("Copies/a.txt", "a")
        try makeFile("Tax/b.txt", "b")
        _ = try await learn()
        var source = SmartFilingSource()
        source.setReads(["Copies"], false)
        let after = try await learn(source)
        #expect(after.files.values.map(\.name) == ["b.txt"])
    }

    @Test func aDocumentWithoutTextIsCountedAsOne() async throws {
        try makeFile("empty.txt", "")
        let knowledge = try await learn()
        #expect(knowledge.silent == Set(knowledge.files.keys))
    }

    @Test func manyDocumentsGoInSeveralLessons() async throws {
        let count = SmartFilingLearner.documentsInLesson + 3
        for number in 0..<count { try makeFile("\(number).txt", "\(number)") }
        let knowledge = try await learn()
        #expect(knowledge.files.count == count)
        #expect(host.smartFiling.lessons.map(\.isLast) == [false, true])
        #expect(
            host.smartFiling.lessons.map(\.added.count) == [
                SmartFilingLearner.documentsInLesson, 3,
            ])
    }

    /// What was read before it stopped is not read again.
    @Test func goesOnWhereItWasStopped() async throws {
        let count = SmartFilingLearner.documentsInLesson + 3
        for number in 0..<count { try makeFile("\(number).txt", "\(number)") }
        let lessons = Mutex(0)
        host.smartFiling.setLearned { lesson in
            let given = lessons.withLock { count in
                count += 1
                return count
            }
            guard given != 2 else { return nil }
            return SmartFilingLearned(
                memory: SmartFilingMemory(data: Data()),
                report: lesson.isLast ? SmartFilingReport(folders: [], mixups: [], copies: []) : nil
            )
        }
        await #expect(throws: SmartFilingProblem.mayNotWork) { try await learn() }
        let half = await store.knowledge(
            ofFolder: "A", by: SmartFilingAddOn(id: "smartFiling", version: 1))
        #expect(half?.files.count == SmartFilingLearner.documentsInLesson)
        #expect(half?.isComplete == false)
        let whole = try await learn()
        #expect(whole.isComplete)
        #expect(whole.files.count == count)
        #expect(host.smartFiling.requests.count == count + 3)
    }

    @Test func withoutALicenceItSaysSo() async throws {
        try makeFile("a.txt", "a")
        host.smartFiling.setRecord { _ in nil }
        await #expect(throws: SmartFilingProblem.mayNotWork) { try await learn() }
    }

    /// A drive that is not attached says nothing of what is on it.
    @Test func aFolderThatCannotBeReadForgetsNothing() async throws {
        try makeFile("a.txt", "a")
        _ = try await learn()
        try FileManager.default.moveItem(at: root.url("Docs"), to: root.url("Away"))
        await #expect(throws: SmartFilingProblem.folderUnreadable) { try await learn() }
        let kept = await store.knowledge(
            ofFolder: "A", by: SmartFilingAddOn(id: "smartFiling", version: 1))
        #expect(kept?.files.count == 1)
    }

    @Test func picturesAreReadOnlyWhenTheAddOnAsksForThem() async throws {
        try makeFile("a.txt", "a")
        let asked = Mutex<[Set<ModuleContentKind>]>([])
        host.smartFiling.setRecord { request in
            SmartFilingRecord(data: Data(), wantsPictureText: request.content.pictureText == nil)
        }
        let readContents: SmartFilingReader.ReadContents = { _, kinds, _ in
            asked.withLock { $0.append(kinds) }
            return ContentRequest(
                id: "1", contentType: "public.plain-text", byteCount: 1, created: nil,
                modified: nil,
                content: ModuleContent(
                    text: "a", pictureText: kinds.contains(.pictureText) ? ["Logo"] : nil))
        }
        let reader = SmartFilingReader(
            host: host, addOnID: "smartFiling", capabilities: capabilities,
            readContents: readContents)
        let item = try await LocalFileSystem().item(
            at: FileItem.ID(root.url("Docs/a.txt").path))
        let record = try await reader.record(of: item, licence: .none)
        #expect(!record.wantsPictureText)
        #expect(asked.withLock { $0 } == [[.text], [.text, .pictureText]])
    }
}
