import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A place of a month, a quarter or a half to folders on disk (ADR 0190).
@Suite struct SmartFilingDestinationsMonthTests {
    private let root: TempDirectory

    init() throws {
        root = try TempDirectory()
        for month in ["01", "02", "03"] { try root.makeFolder("2025/\(month)/Salary") }
        try root.makeFile("scan.pdf")
    }

    private func destinations(year: Int?, month: Int?) async throws -> [SmartFilingDestination] {
        let place = SmartFilingPlace(
            id: "A", folders: ["{year}", "{month:MM}", "Salary"], year: year, month: month,
            share: 1, documents: 8, documentsOfSender: 3)
        let fileSystem = LocalFileSystem()
        let item = try await fileSystem.item(at: FileItem.ID(root.url("scan.pdf").path))
        return await SmartFilingDestinations(
            fileSystem: fileSystem, roots: ["A": FileItem.ID(root.path)], templates: []
        ).proposal(for: item, by: SmartFilingAdvice(sureness: .ofOne, places: [place], sender: nil))
            .destinations
    }

    @Test func aPlaceIsItsFolderInItsMonth() async throws {
        let found = try await destinations(year: 2025, month: 2)
        #expect(found.map(\.path) == [["2025", "02", "Salary"]])
        #expect(found.first?.isNew == false)
    }

    @Test func aMissingMonthOfAYearThatIsThereIsNew() async throws {
        let found = try await destinations(year: 2025, month: 4)
        #expect(found.map(\.path) == [["2025", "04", "Salary"]])
        #expect(found.first?.isNew == true)
    }

    @Test func aMissingYearStillNeedsATemplate() async throws {
        #expect(try await destinations(year: 2027, month: 1).isEmpty)
    }

    /// The answer comes from another process, whose faults are not to stop Treewise.
    @Test(arguments: [0, 13, -1, Int.max])
    func aMonthThatIsNoneIsNoPlace(_ month: Int) async throws {
        #expect(try await destinations(year: 2025, month: month).isEmpty)
    }

    @Test(arguments: [Int.max, Int.min, 0])
    func aYearThatIsNoneIsNoPlace(_ year: Int) async throws {
        #expect(try await destinations(year: year, month: 1).isEmpty)
    }

    @Test func aPlaceOfAMonthWithoutOneIsNone() async throws {
        #expect(try await destinations(year: 2025, month: nil).isEmpty)
    }
}
