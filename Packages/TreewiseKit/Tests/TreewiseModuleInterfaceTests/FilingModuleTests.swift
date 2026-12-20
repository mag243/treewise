import Foundation
import Testing
import TreewiseModuleInterface

/// What Treewise and an add-on for filing say to one another (ADR 0189).
@Suite struct FilingModuleTests {
    /// Answers with many places, to see a host keep to its limit.
    private struct ManyPlaces: FilingModule {
        let description = AddOnDescription(
            id: "filing",
            kind: .filing(
                FilingCapabilities(
                    contentTypes: [], neededContent: [], contentPages: 1, version: 1)))

        func record(for request: ContentRequest) async throws -> FilingRecord? {
            FilingRecord(data: Data((request.content.text ?? "").utf8))
        }

        func learn(_ lesson: FilingLesson) async throws -> FilingLearned? { nil }

        func advice(on question: FilingQuestion) async throws -> FilingAdvice? {
            let place = FilingPlace(
                id: "a", folders: [question.name], year: nil, share: 1, documents: 1,
                documentsOfSender: 0)
            return FilingAdvice(
                sureness: .ofNone, places: Array(repeating: place, count: 50), sender: nil)
        }
    }

    private let host = InProcessModuleHost(modules: [ManyPlaces()])

    @Test func aPlaceIsWrittenWithItsYear() {
        let place = FilingPlace(
            id: "a", folders: ["{year}", "Tax {year}"], year: 2025, share: 1, documents: 1,
            documentsOfSender: 0)
        #expect(place.folders(in: 2025) == ["2025", "Tax 2025"])
        #expect(place.folders(in: nil) == ["{year}", "Tax {year}"])
    }

    @Test func aHostTakesNoMorePlacesThanItsLimit() async throws {
        let question = FilingQuestion(
            name: "Paper", record: FilingRecord(data: Data()), learned: [], licence: .none)
        let advice = try await host.filingAdvice(moduleID: "filing", question: question)
        #expect(advice?.places.count == AddOnLimits.maximumPlaces)
    }

    @Test func anAddOnForFilingIsNotAskedForNames() async {
        await #expect(throws: NameModuleHostError.moduleFailed) {
            try await host.derivedTemplates(
                moduleID: "filing", names: ["a"], folderName: "", licence: .none)
        }
    }

    @Test func aReportAddsUpItsFolders() {
        let folder = { (asked: Int, right: Int) in
            FilingReport.Folder(
                folders: ["A"], documents: asked, asked: asked, right: right, sureness: .ofOne)
        }
        let report = FilingReport(folders: [folder(10, 9), folder(5, 2)], mixups: [], copies: [])
        #expect(report.asked == 15)
        #expect(report.right == 11)
    }
}
