/// The languages Treewise reads documents' contents in (ADR 0162): those it has words in
/// that are among the Mac's preferred languages, and English, as many invoices are; each
/// on until the user turns it off, one always on. Names of files and folders are read in
/// every language, as a series in one tells it.
public enum DocumentLanguages {
    /// English, read whatever the Mac's languages are.
    public static let english = "en"

    /// The languages the Recognition list shows, each with its switch: those of `known`
    /// among `preferred`, in the Mac's order, then English when it is known.
    public static func shown(known: [String], preferred: [String]) -> [String] {
        var shown: [String] = []
        for code in preferred.compactMap(languageCode) + [english]
        where known.contains(code) && !shown.contains(code) {
            shown.append(code)
        }
        return shown
    }

    /// The languages read: those shown that are not in `turnedOff`, or the first shown
    /// when every one is.
    public static func inUse(known: [String], preferred: [String], turnedOff: Set<String>)
        -> [String]
    {
        let shown = shown(known: known, preferred: preferred)
        let on = shown.filter { !turnedOff.contains($0) }
        return on.isEmpty ? Array(shown.prefix(1)) : on
    }

    /// The language of a code such as `nl-NL` or `en_GB`.
    private static func languageCode(_ code: String) -> String? {
        code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { $0.lowercased() }
    }
}
