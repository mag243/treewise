import Foundation

/// Which parts of a choice of parts give a file a name, and in which order (ADR 0064).
extension NameTemplate {
    /// The variants in the order their names are offered: the one the current name fits;
    /// one with fields from the document's contents whose every field `values` fill, as the document
    /// knows more than the name a file happens to have; one without fixed text, as
    /// `{text}`, when `values` fill every field of it, so the name says something of its
    /// own; the others by how many names in the folder fit them; and one without fixed
    /// text that leaves a gap last.
    func ordered(
        _ variants: [Variant], values: [String: Value], context: Context, fixed: [String: String]
    ) -> [Variant] {
        guard variants.count > 1 else { return variants }
        let fromContents = Set(Field.fromContents.map(\.valueKey))
        let supplied = Self.suppliedKeys(values: values)
        let keyed = variants.enumerated().map { index, variant in
            let match = Self.matcher(for: variant.parts, fixed: fixed)
            let fitsCurrent = variant.hasFixedText && match(context.currentName) != nil
            let fitting = context.siblingNames.count { match($0) != nil }
            // Treewise fills the period itself, once the part is made; one of the document's
            // date only when that is there.
            let gaps = Self.gapKeys(in: variant.parts, values: values)
                .filter { !supplied.contains($0) }
            let isFilledByTheDocument =
                gaps.isEmpty
                && Self.fields(in: variant.parts).contains { fromContents.contains($0.valueKey) }
            let rank: Int
            if isFilledByTheDocument {
                rank = OptionRank.filledByTheDocument
            } else if variant.hasFixedText {
                rank = OptionRank.withFixedText
            } else {
                rank = gaps.isEmpty ? OptionRank.ownWords : OptionRank.ownWordsWithAGap
            }
            return (key: (fitsCurrent ? 0 : 1, rank, -fitting, index), variant: variant)
        }
        return keyed.sorted { $0.key < $1.key }.map(\.variant)
    }

    /// The keys of the fields Treewise has a value for, or leaves for the user to check.
    private static func suppliedKeys(values: [String: Value]) -> Set<String> {
        let contentDate = Field(name: Field.dateName, kind: .date, source: .content)
        let sources: [Field.Source] =
            values[contentDate.valueKey] == nil ? [.file] : [.file, .content]
        let sourced = sources.flatMap { source in
            Field.periods.map { Field(name: $0.name, kind: .period, source: source).valueKey }
        }
        return Set(Field.suppliedByTreewise.map(\.name) + sourced)
    }

    /// The order of the options of the parts the current name does not fit, the first first.
    private enum OptionRank {
        static let filledByTheDocument = 0
        static let ownWords = 1
        static let withFixedText = 2
        static let ownWordsWithAGap = 3
    }

    /// Whether a part of a choice is offered with the name it made: not when it leaves a gap
    /// for a field from the document's contents, as `{kind}`, unless the current name fits
    /// it. Such a field tells what kind of name the part is for, and without its value the
    /// part is a guess; `{text}` and a date leave a gap to fill in.
    func isOffered(
        _ variant: Variant, making made: MadeName, context: Context, fixed: [String: String]
    ) -> Bool {
        let fromContents = Set(Field.fromContents.map(\.valueKey))
        guard made.gaps.contains(where: fromContents.contains) else { return true }
        return Self.matcher(for: variant.parts, fixed: fixed)(context.currentName) != nil
    }

    /// The names of the parts of a choice that are offered, in their order; all of them
    /// when none is, so a file is not left without a name to fill in.
    func offered(
        _ made: [(variant: Variant, name: MadeName)], context: Context, fixed: [String: String]
    ) -> [MadeName] {
        let offered = made.filter {
            isOffered($0.variant, making: $0.name, context: context, fixed: fixed)
        }
        return (offered.isEmpty ? made : offered).map(\.name)
    }
}
