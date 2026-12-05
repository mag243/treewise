import Testing
import TreewiseCore

/// Two text fields with nothing but spaces between them cannot be told apart in a name, so
/// the pattern editor says so (ADR 0170).
@Suite struct NameTemplateFieldsRunTogetherTests {
    private static let fields = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "number", kind: .number),
        NameTemplate.Field(name: "text", kind: .text),
    ]

    private func together(_ pattern: String) throws -> [String]? {
        try NameTemplate.parse(pattern, fields: Self.fields).get().fieldsRunTogether
            .map { [$0.first, $0.second] }
    }

    @Test(arguments: ["{date:yyyy.MM.dd} {sender} {text}", "{sender}{text}"])
    func namesTwoTextFieldsWithOnlySpacesBetween(pattern: String) throws {
        #expect(try together(pattern) == ["sender", "text"])
    }

    @Test(arguments: [
        "{date:yyyy.MM.dd} {sender} - {text}", "{date:yyyy.MM.dd} {text}",
        "{sender} {number} {text}", "{number} {text}",
    ])
    func namesNoFieldsThatCanBeToldApart(pattern: String) throws {
        #expect(try together(pattern) == nil)
    }
}
