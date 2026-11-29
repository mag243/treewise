/// Writes a value as one word for a POSIX shell, so whatever it holds never ends or extends
/// the command it is put in (ADR 0155).
public enum ShellQuote {
    /// The characters a word may hold as they are: none of them means anything to the shell.
    private static let plain = Set(
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/-")

    /// `value` as it is when it holds only plain characters, else in single quotes with
    /// each `'` written `'\''`; an empty value is `''`, so it stays a word.
    public static func word(_ value: String) -> String {
        if !value.isEmpty, value.allSatisfy(plain.contains) { return value }
        return "'" + value.replacing("'", with: "'\\''") + "'"
    }
}
