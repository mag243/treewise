import Foundation

extension NameTemplate {
    /// What follows a field's `:`, besides the series of `{seq}` (ADR 0064, ADR 0089).
    enum FieldFormat: Hashable, Sendable {
        /// A date's format, as `{date:yyyy.MM.dd}`.
        case date(DateTemplate)
        /// A year in two digits, `{year:yy}`.
        case twoDigitYear
        /// A year moved by whole years, `{year:-1}` or `{year:yy:-1}` (ADR 0207).
        case movedYear(Int, twoDigits: Bool)
        /// A month's format, nil for two digits, and which period it is, `{month:MMMM:-1}`.
        case period(DateTemplate?, PeriodMove)
        /// The folder this many levels up from the item, `{folder:2}`; 1 is the folder that
        /// holds it.
        case level(Int)
        /// Text written all small, all capitals, or each word starting with a capital.
        case textCase(TextCase)
        /// The user's own words for kinds of document, `{kind:Nota|Prijsopgave|Brief}`
        /// (ADR 0159).
        case kindWords([String])
        /// The language a kind of document is written in, `{kind:@nl}`.
        case kindLanguage(String)

        /// What follows a field's `:` in a name pattern, or nil when the field does not take
        /// it: what its kind takes everywhere, and which period or year is meant (ADR 0207).
        init?(_ text: String, for field: Field) {
            let read: FieldFormat? =
                switch field.kind {
                case .period:
                    CalendarPeriod.Unit(rawValue: field.name).flatMap {
                        periodFormat(text, for: $0)
                    }
                // A year from the document is what the document says, and is not moved.
                case .year where field.source == nil: yearFormat(text)
                default: Self.read(text, for: field.kind)
                }
            guard let read else { return nil }
            self = read
        }

        /// What follows a field's `:`, read for a field of this kind, or nil when the field
        /// does not take it.
        init?(_ text: String, for kind: Field.Kind) {
            guard let format = Self.read(text, for: kind) else { return nil }
            self = format
        }

        private static func read(_ text: String, for kind: Field.Kind) -> FieldFormat? {
            switch kind {
            case .date: DateTemplate(text).map(FieldFormat.date)
            case .year: text == "yy" ? .twoDigitYear : nil
            case .fixed: level(text)
            case .text, .number: TextCase(rawValue: text).map(FieldFormat.textCase)
            case .documentKind: self.kind(text)
            case .sequence, .period: nil
            }
        }

        /// A folder's level: a whole number from 1.
        private static func level(_ text: String) -> FieldFormat? {
            guard text.allSatisfy({ $0.isASCII && $0.isNumber }), let level = Int(text), level >= 1
            else { return nil }
            return .level(level)
        }

        /// A language after `@`, or words separated by `|`, none of them empty.
        private static func kind(_ text: String) -> FieldFormat? {
            if text.hasPrefix("@") {
                let language = String(text.dropFirst())
                return DocumentKind.languages.contains(language) ? .kindLanguage(language) : nil
            }
            let words = text.split(separator: "|", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            return words.contains(where: \.isEmpty) ? nil : .kindWords(words)
        }

        /// The word this format writes for a kind of document: the user's word that names
        /// it, or Treewise's first word in the format's language or the app's.
        static func word(for kind: DocumentKind, format: FieldFormat?) -> String? {
            switch format {
            case .kindWords(let words): words.first { DocumentKind(word: $0) == kind }
            case .kindLanguage(let language): kind.words(in: language).first
            default: kind.words(in: DocumentKind.appLanguage).first
            }
        }

        /// The words a field of this format recognizes in a name.
        static func recognizedWords(format: FieldFormat?) -> [String] {
            if case .kindWords(let words) = format { return words }
            return DocumentKind.allCases.flatMap(\.allWords)
        }

        /// The date's format, for a date field.
        var dateTemplate: DateTemplate? {
            if case .date(let template) = self { template } else { nil }
        }
    }

    /// How the text of a field is written (ADR 0089).
    enum TextCase: String, Hashable, Sendable {
        case lower, upper, title

        /// The text in this case, by the rules of `locale`. Title case raises the first
        /// letter of each word and leaves the rest as given, so `VAT` stays `VAT`.
        func apply(to text: String, locale: Locale = .current) -> String {
            switch self {
            case .lower: return text.lowercased(with: locale)
            case .upper: return text.uppercased(with: locale)
            case .title:
                return text.split(separator: " ", omittingEmptySubsequences: false).map { word in
                    word.prefix(1).uppercased(with: locale) + word.dropFirst()
                }.joined(separator: " ")
            }
        }

        /// A regular expression for a field in this case: any text for a text field, one
        /// word holding a digit for a number field.
        func pattern(text: Bool) -> String {
            switch (self, text) {
            case (.lower, true): "[^\\p{Lu}]+?"
            case (.upper, true): "[^\\p{Ll}]+?"
            case (.title, true): "[^\\p{Ll} ][^ ]*?(?: [^\\p{Ll} ][^ ]*?)*?"
            case (.lower, false): "[^ \\p{Lu}]*[0-9][^ \\p{Lu}]*"
            case (.upper, false): "[^ \\p{Ll}]*[0-9][^ \\p{Ll}]*"
            case (.title, false): "(?=[^ ]*[0-9])[^ \\p{Ll}][^ ]*"
            }
        }
    }

    /// The key under which a folder's name is passed: `folder`, or `folder:2` and higher for
    /// the folders above it (ADR 0089).
    public static func folderKey(level: Int) -> String {
        level <= 1 ? Field.folder.name : "\(Field.folder.name):\(level)"
    }

    /// The names of a folder and the folders above it, nearest first, up to its volume: in
    /// `/Volumes/T7/Clients` that is `Clients` and `T7`. A place inside an archive counts
    /// the folders in it, then the archive, then the folders it is in (ADR 0076, ADR 0089).
    public static func folderNames(of folder: FileItem.ID) -> [String] {
        let volumes = "/Volumes/"
        func parts(of path: String) -> [String] {
            let inside = path.hasPrefix(volumes) ? String(path.dropFirst(volumes.count)) : path
            return inside.split(separator: "/").map(String.init)
        }
        guard let place = ArchivePath(folder) else { return parts(of: folder.rawValue).reversed() }
        return (parts(of: place.archive.rawValue) + parts(of: place.entry)).reversed()
    }

    /// The names of the folders above an item, nearest first, by the keys a template reads
    /// them under: `folder`, `folder:2`, … (ADR 0089).
    public static func folderValues(_ names: [String]) -> [String: String] {
        Dictionary(
            uniqueKeysWithValues: names.enumerated().map {
                (folderKey(level: $0.offset + 1), $0.element)
            })
    }
}
