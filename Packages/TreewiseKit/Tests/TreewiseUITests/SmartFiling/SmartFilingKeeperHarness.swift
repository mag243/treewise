import Foundation
import Synchronization
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A keeper on folders of a test's own, with an add-on that takes the first word of a
/// document for the folder of 2025 it belongs in.
@MainActor
final class SmartFilingKeeperHarness {
    static let addOnID = "smartFiling"

    let root: TempDirectory
    let host: ScriptedModuleHost
    let changes = ScriptedTreeChanges()
    let folders: FolderSettingsStore
    let store: SmartFilingStore
    let watched: WatchedFolderStore
    /// The priorities documents were read at, in order.
    let readPriorities = PriorityLog()
    /// Holds the reading of documents while a test closes it.
    let gate = Gate()
    var isOn = true
    /// How long it is quiet below a folder before it is read again; set before the keeper is.
    var quietTime: Duration = .zero
    private(set) lazy var keeper = makeKeeper()

    init() throws {
        root = try TempDirectory()
        for folder in ["private", "In", "Docs/2025/Salary", "Docs/2025/Tax"] {
            try root.makeFolder(folder)
        }
        host = ScriptedModuleHost(
            modules: [
                AddOnDescription(
                    id: Self.addOnID,
                    kind: .smartFiling(
                        SmartFilingCapabilities(
                            contentTypes: ["public.plain-text"], neededContent: [.text],
                            contentPages: 1, version: 1)))
            ], answers: [:])
        folders = FolderSettingsStore(directory: root.url("private"))
        store = SmartFilingStore(directory: root.url("private/SmartFiling"))
        watched = WatchedFolderStore(directory: root.url("private"))
        script()
    }

    /// Another keeper on the same folders, as after Treewise was quit and opened.
    func makeKeeper() -> SmartFilingKeeper {
        SmartFilingKeeper(
            dependencies: SmartFilingDependencies(
                host: host, isOn: { [weak self] _ in self?.isOn ?? false }, licence: { .none },
                folders: folders, store: store, watched: watched, fileSystem: LocalFileSystem(),
                changes: changes, templates: MemoryFolderTemplates(), deviceName: "Mac",
                quietTime: quietTime,
                readContents: { [readPriorities, gate] item, kinds, pages in
                    await gate.pass()
                    readPriorities.add(Task.currentPriority)
                    return await SmartFilingReader.readingAway(item, kinds, pages)
                }))
    }

    private func script() {
        host.smartFiling.setRecord { request in
            SmartFilingRecord(
                data: Data((request.content.text ?? "").utf8),
                saysSomething: request.content.text?.isEmpty == false)
        }
        host.smartFiling.setLearned { lesson in
            SmartFilingLearned(
                memory: SmartFilingMemory(data: Data("known".utf8)),
                report: lesson.isLast ? SmartFilingReport(folders: [], mixups: [], copies: []) : nil
            )
        }
        host.smartFiling.setAdvice { question in
            let word = String(bytes: question.record.data, encoding: .utf8) ?? ""
            guard let learned = question.learned.first, word != "unknown" else {
                return SmartFilingAdvice(sureness: .ofNone, places: [], sender: nil)
            }
            let names = word.split(separator: " ").map(String.init)
            return SmartFilingAdvice(
                sureness: names.count == 1 ? .ofOne : .ofOneOfThree,
                places: names.map {
                    SmartFilingPlace(
                        id: learned.id, folders: ["{year}", $0], year: 2025, share: 1,
                        documents: 1, documentsOfSender: 0)
                }, sender: nil)
        }
    }

    var docs: FileItem.ID { FileItem.ID(root.url("Docs").path) }
    var inbox: FileItem.ID { FileItem.ID(root.url("In").path) }

    func item(_ path: String) async throws -> FileItem {
        try await LocalFileSystem().item(at: FileItem.ID(root.url(path).path))
    }

    /// Has the keeper learn from Docs and read it.
    func learnFromDocs() async {
        await keeper.refresh()
        await keeper.learn(from: docs, keeper.newSource)
        await keeper.settle()
    }

    /// Watches In, with the files that are there.
    func watchInbox(_ change: (inout WatchedFolder) -> Void = { _ in }) async {
        var folder = keeper.newWatchedFolder(at: inbox)
        folder.includesFilesThere = true
        change(&folder)
        await keeper.watch(folder)
        await keeper.settle()
    }

    /// Waits until work that a change started made `condition` hold.
    func wait(until condition: @MainActor () -> Bool) async {
        _ = await eventuallyOnDisk(condition)
        await keeper.settle()
    }
}

/// The priorities work ran at, in order.
final class PriorityLog: Sendable {
    private let priorities = Mutex<[TaskPriority]>([])

    /// All so far.
    var all: [TaskPriority] { priorities.withLock { $0 } }

    func add(_ priority: TaskPriority) { priorities.withLock { $0.append(priority) } }

    func clear() { priorities.withLock { $0 = [] } }
}
