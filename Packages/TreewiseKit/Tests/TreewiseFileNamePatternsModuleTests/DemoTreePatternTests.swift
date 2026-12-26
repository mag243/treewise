import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// The pattern and the proposals of the demo tree's folder of tax letters, as Suggest
/// Names shows them on the sandbox volumes and in the screenshots (ADR 0019, ADR 0041),
/// read from the tree's own list.
@Suite struct DemoTreePatternTests {
    private static let folder = "Taxes"
    private static let pattern =
        "{date:yyyy.MM.dd} Tax Office - <VAT {year}.Q{quarter:-1}|Payroll {year}.{month:-1}|{text}>"
    private static let fields =
        FileNamePatternsModule.fields + NameTemplate.Field.suppliedByTreewise

    /// The files of the folder with the day each was changed, from `tools/sandbox/demo-tree.tsv`.
    private static let files: [(name: String, date: SuggestedDate)] = {
        let levelsToTheRepository = 5
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<levelsToTheRepository { root.deleteLastPathComponent() }
        let list = root.appendingPathComponent("tools/sandbox/demo-tree.tsv")
        let text = (try? String(contentsOf: list, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { line in
            let columns = line.split(separator: "\t").map(String.init)
            let path = columns[0].split(separator: "/").map(String.init)
            guard columns.count >= 3, columns[1] == "file", path.dropLast().last == folder,
                let name = path.last
            else { return nil }
            let day = columns[2].prefix { $0 != " " }.split(separator: "-").compactMap { Int($0) }
            guard day.count == 3 else { return nil }
            let date = SuggestedDate(year: day[0], month: day[1], day: day[2], source: .fileSystem)
            return (name, date)
        }
    }()

    private func proposals(for name: String) async throws -> [NameProposal] {
        let names = Self.files.map(\.name)
        let date = try #require(Self.files.first { $0.name == name }?.date)
        let template = try NameTemplate.parse(Self.pattern, fields: Self.fields).get()
        let request = NameRequest(
            id: "1", name: name, contentType: "com.adobe.pdf", byteCount: nil, created: nil,
            modified: nil, suggestedDate: date, siblingNames: names.filter { $0 != name },
            folderName: Self.folder)
        return NameProposal.make(
            from: try await FileNamePatternsModule().fieldValues(for: request), template: template,
            moduleID: "patterns", folderName: Self.folder, suggestedDate: date,
            folderNames: FolderNames(names).writtenRight(by: template), currentName: name)
    }

    @Test func recognizesTheChoiceOfTheTaxFolder() {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: Self.files.map(\.name), folderName: Self.folder, licence: .none)
        #expect(templates.first == Self.pattern)
    }

    @Test func offersTheMisspelledNameWrittenRight() async throws {
        let first = try await proposals(for: "2026.02.23 Tax Ofice - Payroll 2026.01.pdf").first
        #expect(first?.name == "2026.02.23 Tax Office - Payroll 2026.01")
        #expect(first?.repair == .fixedText)
    }

    @Test(arguments: [
        ("Payment reminder.pdf", "2026.03.02 Tax Office - Payment reminder"),
        ("2026-03-20 Late filing notice.pdf", "2026.03.20 Tax Office - Late filing notice"),
    ])
    func offersALetterItsOwnWordsFirst(name: String, first: String) async throws {
        #expect(try await proposals(for: name).first?.name == first)
    }

    /// A scan of March is offered the periods before it: the fourth quarter, which is there,
    /// with the next one second, and February.
    @Test func offersAScanThePeriodsOfItsDate() async throws {
        #expect(
            try await proposals(for: "scan0042.pdf").map(\.name) == [
                "2026.03.12 Tax Office - VAT 2025.Q4", "2026.03.12 Tax Office - VAT 2026.Q1",
                "2026.03.12 Tax Office - Payroll 2026.02",
                "2026.03.12 Tax Office - \(NameTemplate.gap)",
            ])
    }
}
