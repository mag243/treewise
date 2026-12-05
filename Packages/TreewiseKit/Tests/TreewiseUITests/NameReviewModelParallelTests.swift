import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The overview asks the add-ons in parallel, within limits (ADR 0073). The host holds its
/// answers back until as many requests are open as the limits allow.
extension NameReviewModelTests {
    private func addFiles(_ count: Int, ending: String) -> [FileItem] {
        (1...count).map { addFile("scan \($0).\(ending)") }
    }

    private func turnOn(_ ids: [String]) async {
        await store.save(FolderSettings(enabledModules: ids, templates: [:]), forFolderAt: "review")
    }

    private func bothModules() -> ScriptedModuleHost {
        host(
            modules: [Self.freeDescription, Self.paidDescription],
            answers: [
                Self.free: .success([["text": .text("New")]]),
                Self.paid: .success([["company": .text("Acme")]]),
            ])
    }

    @Test
    func asksAnAddOnThatReadsNamesForFourFilesAtOnce() async {
        let files = addFiles(10, ending: "txt")
        let host = host()
        host.holdAnswers(untilOpen: 4, total: files.count)
        let model = await model(host)
        #expect(host.mostOpenAtOnce[Self.free] == 4)
        #expect(model.readingCount == 0)
        #expect(files.allSatisfy { model.session?.entry($0.id)?.currentName != nil })
    }

    @Test
    func asksAnAddOnThatReadsContentsForAsManyFilesAtOnceAsHalfTheCores() async {
        await turnOn([Self.paid])
        let limit = NameReviewModel.contentReadersAtOnce
        let files = addFiles(limit + 3, ending: "pdf")
        let host = bothModules()
        host.holdAnswers(untilOpen: limit, total: files.count)
        _ = await model(host)
        #expect(host.mostOpenAtOnce[Self.paid] == limit)
    }

    /// Half the cores, at least 2 (ADR 0073, amended 2026-12-05).
    @Test(arguments: [(cores: 1, readers: 2), (3, 2), (8, 4), (10, 5), (24, 12)])
    func readsHalfTheCoresWorthOfDocumentsAtOnce(cores: Int, readers: Int) {
        #expect(NameReviewModel.contentReaders(cores: cores) == readers)
    }

    /// The rows, recognizing and the logos share one limit: once as many documents are read
    /// as may be, the next waits for one to finish.
    @Test
    func waitsForAPlaceOnceAsManyDocumentsAreReadAsMay() async {
        let model = await model(host())
        let limit = NameReviewModel.contentReadersAtOnce
        for _ in 0..<limit { await model.takeReadingSlot() }
        let waiting = Task { await model.takeReadingSlot() }
        for _ in 0..<Self.yields where model.waitingForReadingSlot.isEmpty { await Task.yield() }
        #expect(model.waitingForReadingSlot.count == 1)
        model.giveReadingSlot()
        await waiting.value
        #expect(model.readingSlotsInUse == limit)
        #expect(model.waitingForReadingSlot.isEmpty)
    }

    /// How often the test lets the waiting reading run before it looks.
    private static let yields = 10_000

    @Test
    func asksTheAddOnsAtTheSameTime() async {
        await turnOn([Self.free, Self.paid])
        let files = addFiles(3, ending: "pdf")
        let host = bothModules()
        let contents = min(files.count, NameReviewModel.contentReadersAtOnce)
        // Every file is open for the add-on that reads names; for the one that reads
        // contents, as many as may be read at once.
        host.holdAnswers(untilOpen: files.count + contents, total: 2 * files.count)
        _ = await model(host)
        #expect(host.mostOpenAtOnce == [Self.free: 3, Self.paid: contents])
    }

    @Test func asksAboutTheSelectedFileFirst() async {
        await turnOn([Self.free])
        let files = addFiles(4, ending: "pdf")
        let host = bothModules()
        let model = await model(host)
        model.selectedID = files[3].id
        await model.setModule(Self.paid, on: true)
        await model.waitUntilRead()
        let asked = host.askedOrder(of: Self.paid)
        #expect(asked.count == files.count)
        // Two are asked at once, the selected one among the first.
        #expect(asked.prefix(2).contains(files[3].id.rawValue))
    }
}
