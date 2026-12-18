import Foundation

/// Which parts of a choice of parts give a file a name, and in which order (ADR 0064).
extension NameTemplate {
    /// The variants in the order their names are offered: the one the current name fits,
    /// then one without fixed text, as `{text}`, when `values` fill every field of it, so
    /// the name says something of its own, then the others by how many names in the folder
    /// fit them, and one without fixed text that leaves a gap last.
    func ordered(
        _ variants: [Variant], values: [String: Value], context: Context, fixed: [String: String]
    ) -> [Variant] {
        guard variants.count > 1 else { return variants }
        let keyed = variants.enumerated().map { index, variant in
            let match = Self.matcher(for: variant.parts, fixed: fixed)
            let fitsCurrent = variant.hasFixedText && match(context.currentName) != nil
            let fitting = context.siblingNames.count { match($0) != nil }
            let says = Self.gapKeys(in: variant.parts, values: values).isEmpty
            let rank = variant.hasFixedText ? 1 : (says ? 0 : 2)
            return (key: (fitsCurrent ? 0 : 1, rank, -fitting, index), variant: variant)
        }
        return keyed.sorted { $0.key < $1.key }.map(\.variant)
    }

    /// Whether a part of a choice is offered with the name it made: not when it leaves a gap
    /// for a field from the document's contents, as `{kind}`, unless the current name fits
    /// it. Such a field tells what kind of name the part is for, and without its value the
    /// part is a guess; `{text}` and a date leave a gap to fill in.
    func isOffered(
        _ variant: Variant, making made: MadeName, context: Context, fixed: [String: String]
    ) -> Bool {
        let fromContents = Set(Field.fromContents.map(\.name))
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
