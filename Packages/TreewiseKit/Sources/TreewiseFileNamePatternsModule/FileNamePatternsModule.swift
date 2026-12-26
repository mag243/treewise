import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Follows a folder's pattern from names and file facts alone: it reads no contents
/// (ADR 0055, ADR 0057). It fills in the date the file suggests and what the current name
/// says, leaving out the folder's name; the next number of a series is Treewise's `{seq}`
/// (ADR 0067). It recognizes every pattern in names it can, series by period and choices of
/// parts included, also from the same folder a year before (ADR 0090, ADR 0159).
public struct FileNamePatternsModule: NameModule {
    /// The fields it can fill.
    public static let fields = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "text", kind: .text),
    ]
    /// A name that says nothing: a device's or a program's word with at most a number or a date.
    private static let saysNothing =
        #"^(scan|img|image|dsc|document|doc|file|untitled|naamloos|unbenannt|page|foto|photo|screenshot|invoice|factuur|rechnung)?[ _-]*\(?[0-9 .-]*\)?$"#
    // swiftlint:disable force_try - fixed text; a bad pattern is a programmer error
    /// What separates the parts of a name: a dash or an underscore, with or without spaces;
    /// compiled once.
    private static let partSeparator = try! NSRegularExpression(pattern: " *[-_] *")
    // swiftlint:enable force_try
    private static let edgeSeparators = CharacterSet(charactersIn: " -_")

    /// What this module is.
    public let description = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: fields, defaultTemplate: "{date:yyyy.MM.dd} {text}", isFree: true,
        summaries: summaries,
        recognizes: [
            "{date}", "{text}", "{folder}", "{year}", "{month}", "{month:-1}", "{quarter}",
            "{half}", "{week}", "{seq}",
            "{seq:2-24}", "{seq:2,4,6,8}", "{seq:+10}", "<…|…>",
        ],
        readsYearBefore: true)

    /// What it does, in one line, as Settings shows it (ADR 0088).
    private static let summaries = [
        "en":
            "Suggests names from a file’s date and name, in the pattern its folder uses: dates in many forms, years, quarters, halves and months that continue a series, and names that follow one of several patterns, learned also from the same folder a year before.",
        "nl":
            "Stelt namen voor uit de datum en naam van een bestand, in het patroon van de map: datums in vele vormen, jaartallen, kwartalen, halfjaren en maanden die een reeks voortzetten, en namen die een van meerdere patronen volgen, ook geleerd uit dezelfde map een jaar eerder.",
        "de":
            "Schlägt Namen aus Datum und Namen einer Datei vor, im Muster ihres Ordners: Daten in vielen Formen, Jahre, Quartale, Halbjahre und Monate, die eine Reihe fortsetzen, und Namen, die einem von mehreren Mustern folgen, gelernt auch aus dem selben Ordner ein Jahr davor.",
    ]

    /// Creates the module.
    public init() {}

    /// One set of values, from the request's facts.
    public func fieldValues(for request: NameRequest) async throws -> [[String: NameTemplate.Value]]
    {
        var values: [String: NameTemplate.Value] = [:]
        if let date = request.suggestedDate {
            values["date"] = date.value
            // The file's own date, also for `{date:file}` (ADR 0159).
            values[NameTemplate.Field(name: "date", kind: .date, source: .file).valueKey] =
                date.value
        }
        if let text = Self.meaningfulText(of: request.name, folderName: request.folderName) {
            values["text"] = .text(text)
        }
        return [values]
    }

    /// The template the names follow, if any: of what the recognizer finds and the simpler
    /// reading of a date at the start or a word with a number, the one most names fit
    /// (ADR 0067, ADR 0159).
    public func derivedTemplate(fromNames names: [String], folderName: String) -> String? {
        let simple = TemplateDeriver.template(fromNames: names, folderName: folderName)
        return PatternRecognizer.template(
            fromNames: names, folderName: folderName, also: simple.map { [$0] } ?? [])
            ?? simple
    }

    /// The templates the names might follow, the one most names fit first, learned also from
    /// the same folder a year before when `years` holds its names (ADR 0090); the simpler
    /// reading ranked with the others, or last when it fits too few of them.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        licence: LicenceContext
    ) -> [String] {
        derivedTemplates(
            fromNames: names, folderName: folderName, years: years, partsStartingWithText: false)
    }

    /// The templates the names might follow, as `derivedTemplates(fromNames:folderName:years:licence:)`
    /// gives them. With `partsStartingWithText`, a choice of parts keeps a series whose own
    /// part starts with `{text}`, as `{text} - Invoice {seq}`, which is no part from the
    /// names alone (ADR 0064): for a reader that can tell what that text is, as a module
    /// that reads the sender from the documents.
    /// With `numbersApart`, a number that differs between the names is `{seq}` also where
    /// the numbers do not count on, which from the names alone is part of `{text}`
    /// (ADR 0067): for a reader that can tell it is each document's own number.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, years: FolderYears?,
        partsStartingWithText: Bool, numbersApart: Bool = false
    ) -> [String] {
        let simple = TemplateDeriver.template(fromNames: names, folderName: folderName)
        var templates = PatternRecognizer.templates(
            fromNames: names, folderName: folderName, years: years,
            also: simple.map { [$0] } ?? [], textStarts: partsStartingWithText,
            numbersApart: numbersApart
        ).map(\.text)
        if let simple, !templates.contains(simple) {
            templates.append(simple)
        }
        return templates
    }

    /// The templates the names might follow, the best first.
    public func derivedTemplates(
        fromNames names: [String], folderName: String, licence: LicenceContext
    ) -> [String] {
        derivedTemplates(fromNames: names, folderName: folderName, years: nil, licence: licence)
    }

    private static func meaningfulText(of name: String, folderName: String) -> String? {
        var stem = ProposedName.stem(of: name)
        for format in FileNameParts.dateFormats {
            if let rest = format.rest(afterDateIn: stem) {
                stem = rest
                break
            }
        }
        let text = withoutFolderName(stem, folderName)
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: edgeSeparators)
        guard
            text.range(of: saysNothing, options: [.regularExpression, .caseInsensitive]) == nil
        else { return nil }
        return text
    }

    /// The text without the parts that are the folder's name, or nearly are, with the
    /// separators between the other parts as they were. Only whole parts fall away.
    private static func withoutFolderName(_ text: String, _ folderName: String) -> String {
        guard !folderName.isEmpty else { return text }
        let expression = partSeparator
        var parts: [String] = []
        var separators: [String] = []
        var start = text.startIndex
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            parts.append(String(text[start..<range.lowerBound]))
            separators.append(String(text[range]))
            start = range.upperBound
        }
        parts.append(String(text[start...]))
        var kept = ""
        for (index, part) in parts.enumerated() {
            let isFolder = !part.isEmpty && NearlySameText.matches(part, folderName)
            if !isFolder { kept += part }
            // A part that falls away takes its separator with it.
            if index < separators.count, !isFolder || kept.isEmpty { kept += separators[index] }
        }
        return kept
    }
}
