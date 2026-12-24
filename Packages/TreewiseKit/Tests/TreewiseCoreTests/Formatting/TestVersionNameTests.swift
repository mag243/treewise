import Testing
import TreewiseCore

/// How a version offered as an update is named (ADR 0201).
@Suite struct TestVersionNameTests {
    @Test(arguments: [
        ("https://example.com/releases/download/v1.7.0-beta.2/Treewise.zip", "1.7.0 beta 2"),
        ("https://example.com/releases/download/v1.7.0-beta.12/Treewise.zip", "1.7.0 beta 12"),
        ("https://example.com/releases/download/v1.7.0/Treewise-1.7.0-2026.zip", "1.7.0"),
        ("https://example.com/releases/download/v1.8.0-beta.2/Treewise.zip", "1.7.0"),
        ("https://example.com/releases/download/v1.7.0-beta.x/Treewise.zip", "1.7.0"),
    ])
    func namesATestVersionByItsTag(download: String, name: String) {
        #expect(TestVersionName.text(version: "1.7.0", download: download) == name)
    }
}
