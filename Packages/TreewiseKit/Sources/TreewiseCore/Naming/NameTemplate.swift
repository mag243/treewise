import Foundation

/// A pattern for file names, written like `{date:yyyy.MM.dd} {company}[ - {number}]`:
/// fields, fixed text, and optional parts that fall away when a field is empty. A field can
/// name alternatives, as in `{number|company}`, and the first with a value is written.
/// A choice of parts, as in `<Sales {year}.Q{seq:4}|{text}>`, makes one name per part, and
/// `{year}` and `{seq}` continue the series of names that fit the same part. It both makes
/// a name from values and recognizes one, so Treewise can judge whether a name fits
/// without running a module or reading a file (ADR 0057, 0063, 0064).
///
/// Invariant: every field is one the template was parsed with, and something outside
/// optional parts is required.
public struct NameTemplate: Hashable, Sendable {
    /// A field a module can fill in.
    public struct Field: Hashable, Sendable, Codable {
        /// What a field holds, which decides what it recognizes.
        public enum Kind: String, Hashable, Sendable, Codable {
            /// A date, written in the field's format.
            case date
            /// A word without spaces that holds a digit, like `F26009` or `26G0320014-1`.
            case number
            /// Any text.
            case text
            /// One exact value that Treewise supplies and no module sees, like a folder's name.
            case fixed
            /// The year of a period, which Treewise supplies.
            case year
            /// A running number, which Treewise supplies.
            case sequence
            /// A kind of document, which a module gives as a `DocumentKind` and Treewise writes
            /// as a word (ADR 0159).
            case documentKind
            /// A month, quarter, half or week, which Treewise supplies (ADR 0207).
            case period
        }

        /// The name of the fields for a date.
        static let dateName = "date"
        /// The name of the folder that holds the item, for every module's templates.
        public static let folder = Field(name: "folder", kind: .fixed)
        /// The year of a series' next period, for every module's templates.
        public static let year = Field(name: "year", kind: .year)
        /// The next number of a series, for every module's templates.
        public static let seq = Field(name: "seq", kind: .sequence)
        /// The periods a file can be about, for every module's templates (ADR 0207).
        public static let periods = CalendarPeriod.Unit.allCases.map {
            Field(name: $0.rawValue, kind: .period)
        }
        /// The fields Treewise fills itself, which every module's templates can use.
        public static let suppliedByTreewise = [folder, year, seq] + periods
        /// The fields a document's contents give (ADR 0159): every template knows them, so
        /// a pattern stays valid while the add-on that fills them is off, and leaves a gap
        /// where it gives no value. Names only, not the add-on's code (ADR 0055).
        public static let fromContents = [
            Field(name: "sender", kind: .text), Field(name: "number", kind: .number),
            Field(name: "subject", kind: .text), Field(name: "kind", kind: .documentKind),
        ]

        /// Where a field's value comes from, when the template says so: `{date:content}`
        /// or `{date:file}` (ADR 0159), or in short `{date:c}` and `{date:f}`. Without one,
        /// a date is the file's (ADR 0209).
        public enum Source: String, Hashable, Sendable, Codable, CaseIterable {
            /// What the document says, as an invoice's date.
            case content
            /// The file's own date: inside the file, as a photo's capture date, or the file
            /// system's.
            case file

            /// Its short form after a field's colon, `c` or `f`, its first letter (ADR 0209).
            public var shortForm: String { String(rawValue.prefix(1)) }

            /// The ways to write it after a field's colon, the short one first.
            public var writtenForms: [String] { [shortForm, rawValue] }

            /// The source at the start of what follows a field's `:`, as `content` in
            /// `{date:content:yyyy.MM.dd}`, with what follows it, or nil without one.
            static func leading(_ text: some StringProtocol) -> (source: Source, rest: String?)? {
                let parts = text.split(
                    separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                guard let first = parts.first,
                    let source = allCases.first(where: { $0.writtenForms.contains(String(first)) })
                else { return nil }
                return (source, parts.count > 1 ? String(parts[1]) : nil)
            }

            /// The kinds of field that take this source: a date and a period take both, the
            /// period of that date (ADR 0207), a year only the content's.
            func fits(_ kind: Kind) -> Bool {
                switch self {
                case .content: kind == .date || kind == .period || kind == .year
                case .file: kind == .date || kind == .period
                }
            }
        }

        /// The name written between the braces.
        public let name: String
        /// What the field holds.
        public let kind: Kind
        /// Where its value comes from, when the template says so.
        public let source: Source?

        /// Whether Treewise fills the field, and not a module: a year from the content is the
        /// module's, a period from it is Treewise's, of the date the module read.
        var isSuppliedByTreewise: Bool {
            kind == .period || source == nil && [.fixed, .year, .sequence].contains(kind)
        }

        /// The key its value is found under: its name, or `date:content` and `date:file` for
        /// a source (ADR 0159).
        public var valueKey: String { source.map { "\(name):\($0.rawValue)" } ?? name }

        /// The shortest way to write it between the braces, as `date:c` (ADR 0209).
        public var shortName: String { source.map { "\(name):\($0.shortForm)" } ?? name }

        /// Creates a field.
        public init(name: String, kind: Kind, source: Source? = nil) {
            self.name = name
            self.kind = kind
            self.source = source
        }
    }

    /// A value for a field.
    public enum Value: Hashable, Sendable, Codable {
        /// Text or a number.
        case text(String)
        /// A date.
        case date(year: Int, month: Int, day: Int)

        /// The years a date may have, as a name writes them in four digits.
        private static let years = 1...9999

        /// Whether the value can be written: text always, a date only when it is a real
        /// Gregorian day. A value from an add-on comes from another process, so it is
        /// checked before Treewise writes it (ADR 0057).
        public var isWellFormed: Bool {
            guard case .date(let year, let month, let day) = self else { return true }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
            return Self.years.contains(year)
                && DateComponents(year: year, month: month, day: day).isValidDate(in: calendar)
        }
    }

    /// Why text is not a usable template.
    public enum Problem: Error, Hashable, Sendable {
        /// Nothing is required: the template is empty or only optional.
        case nothingRequired
        /// A `{` or `}` has no partner, or the braces hold no field name.
        case unbalancedBraces
        /// A `[` or `]` has no partner.
        case unbalancedBrackets
        /// An optional part holds another.
        case nestedOptionalParts
        /// A `<` or `>` has no partner.
        case unbalancedAngleBrackets
        /// A choice of parts has an empty part.
        case emptyAlternative
        /// A choice of parts holds an optional part with a field, or another choice, or is inside
        /// one. An optional part of fixed text only may stand in a part of a choice.
        case nestedChoiceOfParts
        /// The field is not one the module knows.
        case unknownField(String)
        /// Fixed text holds `:`, which a name on screen cannot have.
        case containsPathSeparator
        /// What follows `:` does not fit the field: a date format on a date, or a series on
        /// `{seq}` (ADR 0089).
        case invalidFormat
        /// What follows `:` does not fit the period of this name, as `month` (ADR 0207).
        case invalidPeriodFormat(String)
        /// A `{year}` is moved by `move`, as `-1`, beside the period `period`, as `month`,
        /// which is what to move (ADR 0207).
        case movedYear(move: String, besidePeriod: String)
        /// A `{year}` is moved beside this field, as `seq` or `month:-1`, which says which
        /// year it is (ADR 0207).
        case movedYearBeside(String)
    }

    /// What Treewise knows of an item and its folder, for the names a template makes.
    public struct Context: Hashable, Sendable {
        /// The names of the other items in the folder, without their extensions.
        public let siblingNames: [String]
        /// The item's name, without its extension.
        public let currentName: String
        /// The year of the item's date, for a period without a series to continue.
        public let fileYear: Int?
        /// The file's date, for a period in a name without a date.
        public let date: SuggestedDate?
        /// The year of the folder, and the names in it a year before.
        public let folder: FolderYear

        /// Creates a context.
        public init(
            siblingNames: [String], currentName: String, fileYear: Int?,
            date: SuggestedDate? = nil, folder: FolderYear = .none
        ) {
            self.siblingNames = siblingNames
            self.currentName = currentName
            self.fileYear = fileYear
            self.date = date
            self.folder = folder
        }

        /// No folder and no date.
        static let none = Context(siblingNames: [], currentName: "", fileYear: nil)
    }

    /// The year a folder is of, and what the same folder held a year before (ADR 0090).
    public struct FolderYear: Hashable, Sendable {
        /// The year of the nearest folder that is one, or nil.
        public let year: Int?
        /// The names a year before, without their extensions.
        public let namesYearBefore: [String]
        /// The folders' names a year before, by the keys a template reads them under.
        public let valuesYearBefore: [String: String]

        /// A folder of no year.
        public static let none = FolderYear(
            folders: [], namesYearBefore: [])

        /// The year of `folders`, the item's folder first and then those above it.
        public init(folders: [String], namesYearBefore: [String]) {
            let index = folders.firstIndex { YearFolders.year(named: $0) != nil }
            let year = index.flatMap { YearFolders.year(named: folders[$0]) }
            var before = folders
            if let index, let year { before[index] = String(year - 1) }
            self.year = year
            self.namesYearBefore = namesYearBefore
            valuesYearBefore = NameTemplate.folderValues(before)
        }
    }

    /// What is to be known of the period in a name, with its keyword, as `month` (ADR 0207).
    public enum PeriodNote: Hashable, Sendable {
        /// A name in the folder has this period.
        case alreadyThere(String)
        /// `next` had no period to go on from, and took that of the date.
        case startedFromDate(String)
    }

    /// A name a template made.
    public struct MadeName: Hashable, Sendable {
        /// The name, without an extension.
        public let name: String
        /// Whether its `{year}` or its period is from the file's date, which is to be checked.
        public let usesFileYear: Bool
        /// The keys of the fields it leaves open, as `sender` or `date:content`, so the
        /// overview can say why (ADR 0159).
        public let gaps: [String]
        /// What is to be known of its period; nil for nothing.
        public let periodNote: PeriodNote?
    }

    /// One piece of a template.
    enum Part: Hashable, Sendable {
        case text(String)
        case field(Field, format: FieldFormat?)
        /// `{seq}`, which gives the numbers of its series (ADR 0064, ADR 0089).
        case counter(Series)
        /// Fields of which the first with a value is written (ADR 0063).
        case choice([Part])
        case optional([Part])
        /// Parts of which each makes a name of its own (ADR 0064).
        case alternatives([[Part]])
    }

    /// What stands for a required field without a value, for the user to fill in.
    public static let gap = "▮"

    /// The template as it was written.
    public let text: String
    let parts: [Part]

    /// Reads a template, for a module's fields and those in `Field.suppliedByTreewise`
    /// that are passed. Spaces count as in the names it makes, single and none at the
    /// ends, so a stray space does not keep it from recognizing its own names.
    public static func parse(_ text: String, fields: [Field]) -> Result<NameTemplate, Problem> {
        var parser = NameTemplateParser(text: singleSpaced(text), fields: fields)
        return parser.parse().map { NameTemplate(text: text, parts: $0) }.flatMap { template in
            template.variants.lazy.compactMap { movedYearProblem(in: $0.parts) }.first
                .map { .failure($0) } ?? .success(template)
        }
    }

    /// The first name these values make, without a folder or a date: see `names`.
    public func name(from values: [String: Value]) -> String? {
        names(from: values, context: .none).first?.name
    }

    /// The names these values make, one per part of a choice of parts, with single spaces,
    /// in the order of `ordered`: the part the current name fits, a part without fixed text
    /// that the values fill, the parts most names in the folder fit, and a part without
    /// fixed text that leaves a gap last. A required field without a value leaves a `gap`,
    /// and an optional part without one falls away. A part whose module fields have no
    /// value at all gives no name, and of the parts of a choice only those `offered`
    /// keeps give one. The names have no extension and are not yet checked: `ProposedName`
    /// does that.
    public func names(from values: [String: Value], context: Context) -> [MadeName] {
        let fixed = Self.fixedValues(in: values)
        let variants = self.variants
        let inOrder = ordered(variants, values: values, context: context, fixed: fixed)
        let made = inOrder.flatMap { variant in
            make(variant.parts, from: values, context: context, fixed: fixed).map { (variant, $0) }
        }
        return variants.count > 1
            ? offered(made, context: context, fixed: fixed) : made.map(\.1)
    }

    /// Whether the template holds a field for a date, and that field has this value.
    public func uses(date value: Value, in values: [String: Value]) -> Bool {
        Self.fields(in: parts).contains { $0.kind == .date && values[$0.valueKey] == value }
    }

    /// Whether a name without its extension fits this template. Fixed text and the
    /// `fixed` values, by field name, compare exactly as written. A fixed field
    /// without a value fits nothing, and neither does a name with stray spaces.
    public func matches(_ name: String, fixed: [String: String] = [:]) -> Bool {
        guard name == Self.singleSpaced(name) else { return false }
        return variants.contains { Self.match(name, $0.parts, fixed: fixed) != nil }
    }

    /// Whether names fit, as `matches` says, for many names with the same `fixed` values:
    /// the expressions are compiled once, not for every name.
    public func matcher(fixed: [String: String] = [:]) -> (String) -> Bool {
        let matchers = variants.map { Self.matcher(for: $0.parts, fixed: fixed) }
        return { name in
            name == Self.singleSpaced(name) && matchers.contains { $0(name) != nil }
        }
    }

    private func make(
        _ parts: [Part], from values: [String: Value], context: Context, fixed: [String: String]
    ) -> [MadeName] {
        let moduleFields = Self.fields(in: parts).filter { !$0.isSuppliedByTreewise }
        guard
            moduleFields.isEmpty
                || moduleFields.contains(where: { field in
                    Self.write(values[field.valueKey], for: field, format: nil) != nil
                })
        else { return [] }
        let periods =
            Self.calendarPeriods(for: parts, values: values, context: context, fixed: fixed)
            ?? [Self.nextPeriod(for: parts, context: context, fixed: fixed)]
        return periods.map { made(parts, from: values, period: $0, current: context.currentName) }
    }

    private func made(
        _ parts: [Part], from values: [String: Value], period: Period, current: String
    ) -> MadeName {
        var all = values
        for (key, number) in period.numbers { all[key] = .text(String(number)) }
        if let year = period.year { all[Field.year.name] = .text(String(year)) }
        if let seq = period.seq { all[Field.seq.name] = .text(seq) }
        let name =
            Self.fill(parts, with: all, current: current, leavingGaps: true) ?? ""
        return MadeName(
            name: Self.singleSpaced(name), usesFileYear: period.usesFileYear,
            gaps: Self.gapKeys(in: parts, values: all), periodNote: period.note)
    }

    /// The folders' names among the values, by the keys `folder`, `folder:2`, … (ADR 0089).
    private static func fixedValues(in values: [String: Value]) -> [String: String] {
        values.reduce(into: [:]) { fixed, entry in
            let isFolder =
                entry.key == Field.folder.name || entry.key.hasPrefix(Field.folder.name + ":")
            if isFolder, case .text(let name) = entry.value { fixed[entry.key] = name }
        }
    }

    /// The words a `{kind:…}` names that Treewise does not know as a kind of document, so
    /// the pattern field can say so (ADR 0159).
    public var unknownKindWords: [String] {
        Self.formats(in: parts).flatMap { format -> [String] in
            guard case .kindWords(let words) = format else { return [] }
            return words.filter { DocumentKind(word: $0) == nil }
        }
    }

    static func formats(in parts: [Part]) -> [FieldFormat] {
        parts.flatMap { part -> [FieldFormat] in
            switch part {
            case .text, .counter: []
            case .field(_, let format): format.map { [$0] } ?? []
            case .optional(let inner), .choice(let inner): formats(in: inner)
            case .alternatives(let all): all.flatMap(formats(in:))
            }
        }
    }

    static func singleSpaced(_ text: String) -> String {
        text.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func fields(in parts: [Part]) -> [Field] {
        parts.flatMap { part -> [Field] in
            switch part {
            case .text: []
            case .field(let field, _): [field]
            case .counter: [Field.seq]
            case .optional(let inner), .choice(let inner): fields(in: inner)
            case .alternatives(let all): all.flatMap(fields(in:))
            }
        }
    }
}
