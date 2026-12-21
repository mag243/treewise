import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

/// What Treewise keeps of the folders it learns from (ADR 0187, ADR 0189).
@Suite struct SmartFilingStoreTests {
    private let root: TempDirectory
    private let store: SmartFilingStore
    private let addOn = SmartFilingAddOn(id: "smartFiling", version: 1)

    init() throws {
        root = try TempDirectory()
        store = SmartFilingStore(directory: root.url("Smart Filing"))
    }

    private func knowledge(_ memory: String = "words") -> SmartFilingKnowledge {
        var knowledge = SmartFilingKnowledge(addOn: addOn)
        knowledge.memory = SmartFilingMemory(data: Data(memory.utf8))
        knowledge.files = [
            3: SmartFilingFile(
                key: .init(volume: "disk", file: 8), folders: ["2025", "Tax"], name: "a.pdf",
                size: 4, modified: Date(timeIntervalSince1970: 10))
        ]
        knowledge.silent = [3]
        knowledge.isComplete = true
        return knowledge
    }

    @Test func givesBackWhatWasKept() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        let restarted = SmartFilingStore(directory: root.url("Smart Filing"))
        #expect(await restarted.knowledge(ofFolder: "A", by: addOn) == knowledge())
        #expect(await restarted.knowledge(ofFolder: "B", by: addOn) == nil)
    }

    /// Another version of the add-on cannot read what this one wrote.
    @Test func whatAnotherVersionWroteIsNotUsed() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        let newer = SmartFilingAddOn(id: "smartFiling", version: 2)
        #expect(await store.knowledge(ofFolder: "A", by: newer) == nil)
    }

    @Test func removingAFoldersKnowledgeLeavesNothingOfItOnDisk() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        try await store.keep(knowledge(), forFolder: "B")
        await store.remove(folder: "A")
        #expect(await store.knowledge(ofFolder: "A", by: addOn) == nil)
        let files = try FileManager.default.contentsOfDirectory(
            at: root.url("Smart Filing"), includingPropertiesForKeys: nil)
        #expect(files.count == 1, "the file goes, not only what was in it (owner, 2026-12-21)")
    }

    @Test func keepsOnlyTheFoldersPointedAt() async throws {
        for id in ["A", "B", "C"] { try await store.keep(knowledge(), forFolder: id) }
        await store.removeAll(except: ["B"])
        #expect(await store.knowledge(ofFolder: "A", by: addOn) == nil)
        #expect(await store.knowledge(ofFolder: "B", by: addOn) != nil)
        let files = try FileManager.default.contentsOfDirectory(
            at: root.url("Smart Filing"), includingPropertiesForKeys: nil)
        #expect(files.count == 1)
    }

    /// What is kept has a limit, on all folders together (ADR 0192).
    @Test func keepingPastTheLimitIsRefusedAndKeepsNothing() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        let one = await store.kept(ofFolder: "A")
        await store.setLimit(one + one / 2)
        await #expect(throws: SmartFilingProblem.tooMuch) {
            try await store.keep(knowledge(), forFolder: "B")
        }
        #expect(await store.knowledge(ofFolder: "B", by: addOn) == nil)
        #expect(await store.knowledge(ofFolder: "A", by: addOn) != nil)
    }

    /// A limit below what is kept removes nothing: a folder kept already may be kept again
    /// as long as it does not grow (ADR 0192).
    @Test func aFolderKeptAgainNoLargerPassesALowerLimit() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        await store.setLimit(1)
        try await store.keep(knowledge(), forFolder: "A")
        await #expect(throws: SmartFilingProblem.tooMuch) {
            try await store.keep(knowledge("many more words than before"), forFolder: "A")
        }
        #expect(await store.knowledge(ofFolder: "A", by: addOn) == knowledge())
    }

    /// A folder kept again counts only once, at its new size.
    @Test func keepingAFolderAgainCountsItOnce() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        let one = await store.kept(ofFolder: "A")
        await store.setLimit(one + one / 2)
        try await store.keep(knowledge("other words"), forFolder: "A")
        #expect(await store.keptInAll() == store.kept(ofFolder: "A"))
    }

    @Test func tellsWhatIsKeptPerFolderAndInAll() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        try await store.keep(knowledge(), forFolder: "B")
        let one = await store.kept(ofFolder: "A")
        #expect(one > 0)
        #expect(await store.kept(ofFolder: "C") == 0)
        #expect(await store.keptInAll() == 2 * one)
    }

    /// The limit is 100 MB until the user chooses another, and stays after a restart.
    @Test func theLimitIsAHundredMegabytesAndIsKept() async throws {
        #expect(await store.limit == 100_000_000)
        await store.setLimit(250_000_000)
        let restarted = SmartFilingStore(directory: root.url("Smart Filing"))
        #expect(await restarted.limit == 250_000_000)
    }

    @Test func aDamagedFileIsAsNone() async throws {
        try await store.keep(knowledge(), forFolder: "A")
        let folder = root.url("Smart Filing")
        let name = try #require(
            try FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        try Data("damaged".utf8).write(to: folder.appendingPathComponent(name))
        #expect(await store.knowledge(ofFolder: "A", by: addOn) == nil)
    }

    /// A folder's id comes off the folder, where anything can have written it.
    @Test(arguments: ["../outside", "/etc/x", "a/b", ""])
    func anIdCannotLeadOutOfTheStore(id: String) async throws {
        try await store.keep(knowledge(), forFolder: id)
        #expect(await store.knowledge(ofFolder: id, by: addOn) == knowledge())
        let beside = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(beside == ["Smart Filing"])
    }
}
