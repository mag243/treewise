import Foundation
import Testing
import TreewiseCore

/// Which fields a name leaves open, so the overview can say why, and a template without the
/// fields no add-on can fill now, for a folder that leaves them out (ADR 0159).
@Suite struct NameTemplateLeavingOutTests {
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "text", kind: .text),
        ]
        + NameTemplate.Field.suppliedByTreewise

    private static let values: [String: NameTemplate.Value] = [
        "date": .date(year: 2026, month: 3, day: 12), "text": .text("x"),
    ]

    private func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: Self.fields).get()
    }

    private func made(_ text: String) throws -> NameTemplate.MadeName? {
        try template(text).names(
            from: Self.values,
            context: .init(
                siblingNames: [], currentName: "", fileYear: nil)
        ).first
    }

    // MARK: - The fields a name leaves open

    @Test func namesTheFieldsItLeavesOpen() throws {
        let name = try made("{date:yyyy.MM.dd} {sender} - {number}")
        #expect(name?.name == "2026.03.12 ▮ - ▮")
        #expect(name?.gaps == ["sender", "number"])
    }

    @Test func namesAFieldWithItsSource() throws {
        #expect(try made("{date:content:yyyy.MM.dd} {text}")?.gaps == ["date:content"])
    }

    @Test func leavesNothingOpenWithEveryValue() throws {
        #expect(try made("{date:yyyy.MM.dd} {text}")?.gaps == [])
    }

    /// An optional part without its value falls away; it is no gap.
    @Test func anOptionalPartIsNoGap() throws {
        #expect(try made("{date:yyyy.MM.dd}[ - {sender}] {text}")?.gaps == [])
    }

    // MARK: - Leaving fields out

    @Test(arguments: [
        (
            "{date:yyyy.MM.dd} {sender} - {kind} - {number}", ["sender", "kind", "number"],
            "2026.03.12"
        ),
        ("{date:yyyy.MM.dd} Tax Office - {subject}", ["subject"], "2026.03.12 Tax Office"),
        ("{sender} - {date:yyyy.MM.dd}", ["sender"], "2026.03.12"),
        ("{date:content:yyyy.MM.dd} {text}", ["date:content"], "x"),
        ("{date:yyyy.MM.dd} {sender}_{text}", ["sender"], "2026.03.12_x"),
        ("{date:yyyy.MM.dd} {number|text}", ["number"], "2026.03.12 x"),
    ])
    func leavesOutFieldsWithTheTextJoiningThem(
        _ pattern: String, _ keys: [String], _ expected: String
    ) throws {
        let without = try #require(try template(pattern).leavingOut(Set(keys)))
        #expect(without.name(from: Self.values) == expected)
    }

    @Test func leavesNothingWhenEveryFieldGoes() throws {
        #expect(try template("{sender} - {number}").leavingOut(["sender", "number"]) == nil)
    }

    @Test func keepsTheTemplateWithoutSuchFields() throws {
        let pattern = try template("{date:yyyy.MM.dd} {text}")
        #expect(pattern.leavingOut(["sender"])?.name(from: Self.values) == "2026.03.12 x")
    }

    @Test func namesTheFieldsATemplateHolds() throws {
        #expect(
            try template("{date:content:yyyy.MM.dd} {sender} - {kind:@nl}").fieldKeys
                == ["date:content", "sender", "kind"])
    }
}
