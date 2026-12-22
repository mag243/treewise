import Foundation
import Testing
import TreewiseModuleInterface

/// What Treewise and an add-on for filing say to one another (ADR 0189).
@Suite struct SmartFilingModuleTests {
    /// Answers with many places, to see a host keep to its limit.
    private struct ManyPlaces: SmartFilingModule {
        let description = AddOnDescription(
            id: "smartFiling",
            kind: .smartFiling(
                SmartFilingCapabilities(
                    contentTypes: [], neededContent: [], contentPages: 1, version: 1)))

        func record(for request: ContentRequest) async throws -> SmartFilingRecord? {
            SmartFilingRecord(data: Data((request.content.text ?? "").utf8))
        }

        func learn(_ lesson: SmartFilingLesson) async throws -> SmartFilingLearned? { nil }

        func advice(on question: SmartFilingQuestion) async throws -> SmartFilingAdvice? {
            let place = SmartFilingPlace(
                id: "a", folders: [question.name], year: nil, share: 1, documents: 1,
                documentsOfSender: 0)
            return SmartFilingAdvice(
                sureness: .ofNone, places: Array(repeating: place, count: 50), sender: nil)
        }
    }

    private let host = InProcessModuleHost(modules: [ManyPlaces()])

    @Test func aPlaceIsWrittenWithItsYear() {
        let place = SmartFilingPlace(
            id: "a", folders: ["{year}", "Tax {year}"], year: 2025, share: 1, documents: 1,
            documentsOfSender: 0)
        #expect(place.folders(in: 2025) == ["2025", "Tax 2025"])
        #expect(place.folders(in: nil) == ["{year}", "Tax {year}"])
    }

    @Test func aHostTakesNoMorePlacesThanItsLimit() async throws {
        let question = SmartFilingQuestion(
            name: "Paper", record: SmartFilingRecord(data: Data()), learned: [], licence: .none)
        let advice = try await host.smartFilingAdvice(moduleID: "smartFiling", question: question)
        #expect(advice?.places.count == AddOnLimits.maximumPlaces)
    }

    @Test func anAddOnForSmartFilingIsNotAskedForNames() async {
        await #expect(throws: NameModuleHostError.moduleFailed) {
            try await host.derivedTemplates(
                moduleID: "smartFiling", names: ["a"], folderName: "", licence: .none)
        }
    }

    @Test func aReportAddsUpItsFolders() {
        let folder = { (asked: Int, right: Int) in
            SmartFilingReport.Folder(
                folders: ["A"], documents: asked, asked: asked, right: right, sureness: .ofOne)
        }
        let report = SmartFilingReport(
            folders: [folder(10, 9), folder(5, 2)], mixups: [], copies: [])
        #expect(report.asked == 15)
        #expect(report.right == 11)
    }
}
