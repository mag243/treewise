import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Recognizes the patterns of a folder's names beyond a date at the start or a word with a
/// number, which `TemplateDeriver` reads (ADR 0067, ADR 0159): a date anywhere, fixed words
/// around fields, a year with a quarter or a month as the next period, and groups of names
/// that call for a choice of parts. It reads only names.
enum PatternRecognizer {
    /// The fewest names that make a group of their own.
    private static let minimumGroup = 2
    /// The share of the names the series of a choice hold together, at the least, for the
    /// choice to be offered: with fewer, most names are of no kind, and the pairs among
    /// them that happen to be alike are no kinds of the folder (ADR 0064).
    private static let choiceShare = (numerator: 3, denominator: 4)
    /// The share of the names a series holds, at the least, to be a part of a choice, beside
    /// `PatternFit.minimumFits` of them: fewer are no kind of the folder (ADR 0064).
    private static let partShare = (numerator: 1, denominator: 10)
    /// The years a four-digit number counts as one, as in Treewise.
    static let years = YearFolders.years
    /// The signs a template reads as its own, which an ending written as fixed text cannot hold.
    private static let templateSigns: Set<Character> = ["[", "]", "{", "}", "<", ">", "|", ":"]
    /// The quarters, halves, months and weeks of a year.
    static let quarters = 1...4
    static let halves = 1...2
    static let months = 1...12
    static let weeks = 1...53

    /// A name's tokens, with the year of the folder it is in, when that folder is one of a
    /// year (ADR 0090).
    struct Named: Hashable {
        let tokens: [NameToken]
        let folderYear: Int?
        /// Whether it is a name of the folder itself, not of the year before.
        var isOwn = true
    }

    /// One piece of a template: fixed text, or a field as the template writes it.
    enum Piece: Hashable {
        case literal(String)
        case field(String)

        var text: String {
            switch self {
            case .literal(let text), .field(let text): text
            }
        }
    }

    /// The template the names follow, or nil when none fits enough of them, by Treewise's
    /// rule for a recognized pattern (ADR 0067); `also` are other readings ranked with them.
    static func template(
        fromNames names: [String], folderName: String, years: FolderYears? = nil,
        also: [String] = []
    ) -> String? {
        let ranked = templates(fromNames: names, folderName: folderName, years: years, also: also)
        let counted = counted(names, folderName: folderName, years: years).count
        guard let best = ranked.first, PatternFit.isRecognized(fits: best.fits, of: counted)
        else { return nil }
        return best.text
    }

    /// The names a pattern is counted against, each with the name its folder has: the
    /// folder's own, or with too few of them, those of the year before too (ADR 0090).
    private static func counted(_ names: [String], folderName: String, years: FolderYears?)
        -> [(stem: String, folder: String)]
    {
        let own = names.map { (ProposedName.stem(of: $0), folderName) }
        guard let years, own.count < PatternFit.minimumFits else { return own }
        let before = folderBefore(folderName, years: years)
        return own + years.namesYearBefore.map { (ProposedName.stem(of: $0), before) }
    }

    /// The name of the same folder a year before: its year one lower when the folder is
    /// its year, else the same.
    private static func folderBefore(_ folderName: String, years: FolderYears) -> String {
        folderName == String(years.year) ? String(years.year - 1) : folderName
    }

    /// The templates the names might follow, each one Treewise offers by its rule (ADR 0067),
    /// the one that fits most first, with how many names fit it. `also` are other readings,
    /// as a date at the start, ranked with the found ones, after them among equals. With
    /// `textStarts`, a choice keeps the parts that start with `{text}` (`parts(of:textStarts:)`).
    /// With `numbersApart`, a number that varies is `{seq}` also where the numbers do not count on.
    static func templates(
        fromNames names: [String], folderName: String, years: FolderYears? = nil,
        also: [String] = [], textStarts: Bool = false, numbersApart: Bool = false
    ) -> [(text: String, fits: Int)] {
        let named = self.named(names, folderName: folderName, years: years)
        guard named.count >= PatternFit.minimumFits else { return [] }
        var groups: [[Named]] = []
        for name in named {
            let shape = name.tokens.map(\.shape)
            if let index = groups.firstIndex(where: { $0[0].tokens.map(\.shape) == shape }) {
                groups[index].append(name)
            } else {
                groups.append([name])
            }
        }
        let series = withEndings(groups.filter { $0.count >= minimumGroup }, among: groups)
        // The names a pattern is counted against decide what is fixed text.
        let ownDecides = names.count >= PatternFit.minimumFits
        let patterns = series.compactMap {
            pattern(
                of: $0, thisYear: years?.year, ownDecides: ownDecides, numbersApart: numbersApart)
        }
        // Only a series with a pattern of its own and enough names, whose part does not
        // start with `{text}`, is a part of a choice and holds its names.
        let large = patterns.filter { isPart($0.count, of: named.count) }
        let (parts, shared) = parts(of: large, textStarts: textStarts)
        let general = parts.map(\.pieces)
        let held = parts.map(\.count).reduce(0, +)
        let leftovers = named.count - held
        var candidates = patterns.map { $0.pieces.map(\.text).joined() }
        if held * choiceShare.denominator >= named.count * choiceShare.numerator,
            let choice = choice(of: general, sharing: shared, withText: leftovers > 0)
        {
            candidates.insert(choice, at: 0)
        }
        return ranked(
            candidates + also, for: counted(names, folderName: folderName, years: years))
    }

    /// Whether a series of `count` names among `names` is a part of a choice: at least
    /// three names, and a tenth of them all.
    private static func isPart(_ count: Int, of names: Int) -> Bool {
        count >= PatternFit.minimumFits
            && count * partShare.denominator >= names * partShare.numerator
    }

    /// The names of the folder and of the same folder a year before, tokenized each by the
    /// name of its own folder.
    private static func named(_ names: [String], folderName: String, years: FolderYears?)
        -> [Named]
    {
        let own = names.map {
            Named(
                tokens: NameTokenizer.tokens(of: ProposedName.stem(of: $0), folderName: folderName),
                folderYear: years?.year)
        }
        guard let years else { return own }
        let before = folderBefore(folderName, years: years)
        return own
            + years.namesYearBefore.map {
                Named(
                    tokens: NameTokenizer.tokens(of: ProposedName.stem(of: $0), folderName: before),
                    folderYear: years.year - 1, isOwn: false)
            }
    }

    /// Each series with the names of one other group that have a word or words more at
    /// their end, as ` correctie`, when only one such group exists and it has fewer names
    /// than the series: that ending is an optional part (ADR 0064). The names join the
    /// series without their ending, and their group is no series of its own.
    private static func withEndings(_ series: [[Named]], among groups: [[Named]])
        -> [(names: [Named], ending: String?)]
    {
        let joined = series.map { endingGroup(for: $0, among: groups) }
        let taken = joined.compactMap(\.taken)
        return zip(series, joined).compactMap { names, join in
            if taken.contains(names) { return nil }
            guard let extra = join.taken, let ending = join.ending else { return (names, nil) }
            let shortened = extra.map {
                Named(
                    tokens: Array($0.tokens.dropLast(2)), folderYear: $0.folderYear,
                    isOwn: $0.isOwn)
            }
            return (names + shortened, ending)
        }
    }

    /// The one group whose names have this series' shape with an ending more, and that
    /// ending, when the group is smaller than the series.
    private static func endingGroup(for names: [Named], among groups: [[Named]])
        -> (taken: [Named]?, ending: String?)
    {
        let tokens = names[0].tokens
        let longer = groups.filter { group in
            guard group[0].tokens.count == tokens.count + 2,
                group[0].tokens.prefix(tokens.count).map(\.shape) == tokens.map(\.shape)
            else { return false }
            return Set(group.map { ending(of: $0.tokens) }).count == 1
                && ending(of: group[0].tokens) != nil
        }
        guard longer.count == 1, let extra = longer.first, extra.count < names.count,
            let ending = ending(of: extra[0].tokens)
        else { return (nil, nil) }
        return (extra, ending)
    }

    /// The last separator and text of a name, as ` correctie`, or nil when it ends otherwise.
    private static func ending(of tokens: [NameToken]) -> String? {
        guard tokens.count >= 2, case .separator(let separator) = tokens[tokens.count - 2],
            case .text(let text) = tokens[tokens.count - 1],
            !separator.contains(where: templateSigns.contains)
        else { return nil }
        return separator + text
    }

    /// The candidates that fit at least half of the names, the one that fits most first,
    /// as Treewise's own matcher reads them.
    private static func ranked(
        _ candidates: [String], for stems: [(stem: String, folder: String)]
    ) -> [(text: String, fits: Int)] {
        let fields = FileNamePatternsModule.fields + NameTemplate.Field.suppliedByTreewise
        var found: [(text: String, fits: Int)] = []
        for text in candidates where !found.contains(where: { $0.text == text }) {
            guard case .success(let template) = NameTemplate.parse(text, fields: fields) else {
                continue
            }
            let fits = stems.count {
                template.matches($0.stem, fixed: [NameTemplate.Field.folder.name: $0.folder])
            }
            if PatternFit.isOffered(fits: fits, of: stems.count) { found.append((text, fits)) }
        }
        // Stable, so among equals the choice of parts, made first, stays first.
        return found.enumerated().sorted {
            $0.element.fits != $1.element.fits
                ? $0.element.fits > $1.element.fits : $0.offset < $1.offset
        }.map(\.element)
    }

    /// How many pieces all `groups` share at their start.
    static func sharedStart(of groups: [[Piece]]) -> Int {
        guard let first = groups.first else { return 0 }
        var shared = 0
        while groups.allSatisfy({ $0.count > shared && $0[shared] == first[shared] }) {
            shared += 1
        }
        return shared
    }

    /// The groups as a choice of parts after the `shared` pieces at their start, with
    /// `{text}` as a last part for the names in no group.
    private static func choice(of groups: [[Piece]], sharing shared: Int, withText: Bool)
        -> String?
    {
        guard groups.count >= 2, shared > 0 else { return nil }
        let parts = groups.map { $0.dropFirst(shared).map(\.text).joined() }
        guard parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        let prefix = groups[0].prefix(shared).map(\.text).joined()
        // Each part once: a group of letters can be `{text}` already, as the names in no
        // group are.
        var choices: [String] = []
        for part in parts + (withText ? ["{text}"] : []) where !choices.contains(part) {
            choices.append(part)
        }
        guard choices.count >= 2 else { return nil }
        return prefix + "<" + choices.joined(separator: "|") + ">"
    }

    /// The pieces of names of one shape: what is the same everywhere, or nearly
    /// (`fixedText`), is fixed text, what varies a field; a number that is no series is read with the words that
    /// vary, and what is between them, as one `{text}`. Nil when two stretches of words vary,
    /// when nothing but `{text}` is left, or when that text is only a number beside fixed words.
    static func generalize(
        _ names: [Named], thisYear: Int?, ownDecides: Bool, numbersApart: Bool
    ) -> [Piece]? {
        let own = names.filter(\.isOwn)
        let deciding = ownDecides && !own.isEmpty ? own : names
        let first = names[0].tokens
        var pieces: [Piece] = []
        var words = 0
        for (index, token) in first.enumerated() {
            let values = names.map { $0.tokens[index].text }
            switch token {
            case .separator(let text): pieces.append(.literal(text))
            case .folder: pieces.append(.field("{folder}"))
            case .date(let format, _):
                pieces.append(.field("{date:\(monthNameFormat(format, texts: values))}"))
            case .text:
                if let text = fixedText(of: deciding.map { $0.tokens[index].text }) {
                    pieces.append(.literal(text))
                } else {
                    words += 1
                    pieces.append(.field("{text}"))
                }
            case .number:
                pieces.append(
                    number(
                        at: index, in: names, values: values, thisYear: thisYear,
                        apart: numbersApart))
            }
        }
        // Two stretches of words that vary are more than one `{text}` can fill.
        guard words <= 1 else { return nil }
        pieces = withTextJoined(pieces)
        let texts = pieces.count { $0 == .field("{text}") }
        let wordsVary = words > 0
        let hasAField = pieces.contains {
            if case .field(let field) = $0 { field != "{text}" } else { false }
        }
        let hasWords = pieces.contains {
            guard case .literal(let text) = $0 else { return false }
            return text.contains { $0.isLetter || $0.isNumber }
        }
        // A pattern of only {text} says nothing about the names, and neither does a word
        // with numbers that are no series as its text (ADR 0067).
        let saysSomething = hasAField || (hasWords && (wordsVary || texts == 0))
        return saysSomething ? pieces : nil
    }

    /// A date format with a month's name made fit for every name of the group: the short
    /// name when every name is one, as `Mar` or `May`, else the full name, and the language that writes most of the names so, when
    /// one does more than the others; without one Treewise writes in the app's language.
    private static func monthNameFormat(_ format: String, texts: [String]) -> String {
        guard format.contains("MMM") else { return format }
        let words = texts.map { $0.filter(\.isLetter) }
        let allShort = words.allSatisfy { word in
            MonthNames.Language.allCases.contains { language in
                months.contains {
                    MonthNames.name(of: $0, short: true, in: language).lowercased()
                        == word.lowercased()
                }
            }
        }
        let fitting = format.replacingOccurrences(of: "MMMM", with: "MMM")
            .replacingOccurrences(of: "MMM", with: allShort ? "MMM" : "MMMM")
        var counts: [MonthNames.Language: Int] = [:]
        for word in words {
            for language in MonthNames.languages(writing: word) {
                counts[language, default: 0] += 1
            }
        }
        let most = counts.values.max() ?? 0
        let leaders = counts.filter { $0.value == most }.map(\.key)
        guard most > 0, leaders.count == 1, let language = leaders.first else { return fitting }
        return fitting + "@" + language.rawValue
    }
}
