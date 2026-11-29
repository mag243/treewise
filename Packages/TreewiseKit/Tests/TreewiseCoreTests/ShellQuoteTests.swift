import Testing
import TreewiseCore

/// A value Treewise fills into a command is one word for the shell, whatever it holds
/// (ADR 0155).
@Suite struct ShellQuoteTests {
    @Test(arguments: [
        ("tidepool", "tidepool"),
        ("/Users/you/Developer/tidepool", "/Users/you/Developer/tidepool"),
        ("v1.2_final-3", "v1.2_final-3"),
        ("", "''"),
        ("Ann's notes.md", "'Ann'\\''s notes.md'"),
        ("two words", "'two words'"),
        ("design; draft.md", "'design; draft.md'"),
        ("$(rm -rf ~)", "'$(rm -rf ~)'"),
        ("`date`", "'`date`'"),
        ("say \"hi\"", "'say \"hi\"'"),
        ("line\nbreak", "'line\nbreak'"),
        ("~/notes", "'~/notes'"),
        ("*.png", "'*.png'"),
        ("Café", "'Café'"),
        ("a=b", "'a=b'"),
    ])
    func quotesAValueAsOneWord(value: String, quoted: String) {
        #expect(ShellQuote.word(value) == quoted)
    }
}
