import Foundation
import Testing
import TreewiseCore

/// `{seq}` with a step, for a series without an end (ADR 0182).
@Suite struct NameTemplateSeriesStepTests {
    private static let fields =
        [NameTemplate.Field(name: "text", kind: .text)] + NameTemplate.Field.suppliedByTreewise

    private func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: Self.fields).get()
    }

    private func problem(_ text: String) -> NameTemplate.Problem? {
        if case .failure(let problem) = NameTemplate.parse(text, fields: Self.fields) {
            return problem
        }
        return nil
    }

    private func next(_ text: String, after siblings: [String] = [], current: String = "scan")
        throws -> String?
    {
        try template(text).names(
            from: [:], context: .init(siblingNames: siblings, currentName: current, fileYear: 2026)
        ).first?.name
    }

    @Test(arguments: [
        "{seq:+10}", "{seq:5+10}", "{seq:0+10}", "{seq:+2}", "{seq:+1}", "{seq:+10:3}",
        "{seq:005+10}", "{seq:1+100}",
    ])
    func readsASeriesWithAStep(_ series: String) {
        #expect(problem("R \(series)") == nil)
    }

    @Test(arguments: [
        "{seq:+}", "{seq:+0}", "{seq:5+}", "{seq:+x}", "{seq:x+10}", "{seq:2-20+2}",
        "{seq:2-+2}", "{seq:2,4+2}", "{seq:+10+10}", "{seq:+-10}", "{seq:+10:0}",
    ])
    func refusesAStepThatIsNoNumberFromOneOrHasAnEnd(_ series: String) {
        #expect(problem("R \(series)") == .invalidFormat)
    }

    @Test(arguments: [
        ("R {seq:+10}", "R 10"), ("R {seq:5+10}", "R 5"), ("R {seq:0+10}", "R 0"),
        ("R {seq:+10:3}", "R 010"), ("R {seq:005+10}", "R 005"), ("R {seq:+1}", "R 1"),
    ])
    func startsAtItsFirstNumber(_ text: String, _ first: String) throws {
        #expect(try next(text) == first)
    }

    @Test(arguments: [
        ("R {seq:+10}", ["R 10", "R 20", "R 30", "R 40"], "R 50"),
        ("R {seq:+10}", ["R 10", "R 20", "R 40"], "R 50"),
        ("R {seq:5+10}", ["R 5", "R 15"], "R 25"),
        ("R {seq:+10}", ["R 90"], "R 100"),
        ("R {seq:+10}", ["R 010", "R 020"], "R 030"),
        ("R {seq:+10:3}", ["R 90"], "R 100"),
        ("R {seq:+10:4}", ["R 90"], "R 0100"),
        ("R {seq:1+10}", ["R 4411", "R 4421", "R 4431"], "R 4441"),
        ("{year} R {seq:+5}", ["2026 R 5", "2026 R 10"], "2026 R 15"),
    ])
    func theNextNumberIsTheStepHigher(_ text: String, _ siblings: [String], _ expected: String)
        throws
    {
        #expect(try next(text, after: siblings) == expected)
    }

    @Test func continuesOnlyFromNamesOnTheStep() throws {
        #expect(try next("R {seq:+10}", after: ["R 20", "R 35", "R 41"]) == "R 30")
    }

    @Test(arguments: [
        ("R {seq:+10}", "R 10", true), ("R {seq:+10}", "R 120", true),
        ("R {seq:+10}", "R 020", true), ("R {seq:+10}", "R 35", false),
        ("R {seq:+10}", "R 5", false), ("R {seq:+10}", "R 0", false),
        ("R {seq:5+10}", "R 5", true), ("R {seq:5+10}", "R 25", true),
        ("R {seq:5+10}", "R 20", false), ("R {seq:15+10}", "R 5", false),
        ("R {seq:0+10}", "R 0", true), ("R {seq:+3}", "R 9", true), ("R {seq:+3}", "R 10", false),
        ("R {seq:+37}", "R 111", true), ("R {seq:+37}", "R 112", false),
        ("R {seq:+10} - {seq:+3}", "R 10 - 9", true),
        ("R {seq:+10} - {seq:+3}", "R 10 - 10", false),
        ("R {seq:+10}[ draft]", "R 20 draft", true), ("R {seq:+10}[ draft]", "R 21 draft", false),
    ])
    func fitsOnlyANumberOnTheStep(_ text: String, _ name: String, _ fits: Bool) throws {
        #expect(try template(text).matches(name) == fits)
    }

    @Test func aNameOffTheStepFallsToALaterPartOfAChoice() throws {
        let choice = try template("<Report {seq:+10}|{text}>")
        #expect(choice.matches("Report 35"))
        #expect(choice.fieldMarks(in: "Report 30").map(\.key) == ["seq"])
        #expect(choice.fieldMarks(in: "Report 35").map(\.key) == ["text"])
    }

    /// A number off the step is no number of the series, so the name is read another way
    /// where it fits one.
    @Test(
        arguments: [
            ("{text}[ {seq:+10}]", "Plan 20", ["text", "seq"]),
            ("{text}[ {seq:+10}]", "Plan 21", ["text"]),
            ("{text}[ {seq:+10}]", "Plan", ["text"]),
            ("{text}[ {seq:+10}][ {seq:+3}]", "Plan 21", ["text", "seq"]),
            ("{text}[ {seq:+10}][ {seq:+3}]", "Plan 22", ["text"]),
        ])
    func readsANameAnotherWayWhereItsNumberIsOffTheStep(
        _ text: String, _ name: String, _ keys: [String]
    ) throws {
        let optional = try template(text)
        #expect(optional.matches(name))
        #expect(optional.fieldMarks(in: name).map(\.key) == keys)
    }

    @Test func offersTheNextOnTheStepForANameOffIt() throws {
        let siblings = ["Report 10", "Report 20", "Report 35"]
        #expect(try !template("Report {seq:+10}").matches("Report 35"))
        #expect(try next("Report {seq:+10}", after: siblings, current: "Report 35") == "Report 30")
        #expect(
            try next("<Report {seq:+10}|{text}>", after: siblings, current: "scan") == "Report 30")
    }

    @Test func marksTheNumberOnTheStepAndNoneOffIt() throws {
        let stepped = try template("{text} {seq:+10}")
        #expect(stepped.fieldMarks(in: "Plan 20").map(\.key) == ["text", "seq"])
        #expect(stepped.fieldMarks(in: "Plan 21").isEmpty)
    }

    @Test(arguments: [
        ("{seq:+10}", "10, 20, 30 …"), ("{seq:5+10}", "5, 15, 25 …"),
        ("{seq:+10:3}", "010, 020, 030 …"), ("{seq:5-}", "5, 6, 7 …"),
    ])
    func showsTheFirstNumbersOfAStep(_ token: String, _ example: String) {
        let field = RecognizedField(
            token, today: Date(timeIntervalSince1970: 0), calendar: Calendar(identifier: .gregorian)
        )
        #expect(field.kind == .series)
        #expect(field.example == example)
    }
}
