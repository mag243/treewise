import Foundation

extension NameTemplate {
    /// What may join a field to the one before it and falls away with it: spaces, dashes,
    /// underscores, dots and commas.
    private static let separators = CharacterSet.whitespaces.union(
        CharacterSet(charactersIn: "-_.,–—"))

    /// The keys of the fields the template holds, as `sender` or `date:content`, in order.
    public var fieldKeys: [String] {
        var seen = Set<String>()
        return Self.fields(in: parts).map(\.valueKey).filter { seen.insert($0).inserted }
    }

    /// The template without the fields of these keys, each with the separators joining it to
    /// the field before it, or to the one after it when it comes first; nil when no field is
    /// left (ADR 0159). Fixed words stay: `{date} Tax Office - {subject}` without `subject`
    /// is `{date} Tax Office`.
    public func leavingOut(_ keys: Set<String>) -> NameTemplate? {
        let kept = Self.parts(parts, leavingOut: keys)
        guard !Self.fields(in: kept).isEmpty else { return nil }
        return NameTemplate(text: text, parts: kept)
    }

    private static func parts(_ parts: [Part], leavingOut keys: Set<String>) -> [Part] {
        var kept: [Part] = []
        var dropsLeadingSeparators = false
        for part in parts {
            guard let part = self.part(part, leavingOut: keys) else {
                if fields(in: kept).isEmpty {
                    dropsLeadingSeparators = true
                } else {
                    trimTrailingSeparators(&kept)
                }
                continue
            }
            if case .text(let text) = part, dropsLeadingSeparators {
                dropsLeadingSeparators = false
                let rest = String(text.drop { $0.unicodeScalars.allSatisfy(separators.contains) })
                if !rest.isEmpty { kept.append(.text(rest)) }
                continue
            }
            kept.append(part)
        }
        return kept
    }

    /// The part without the fields of these keys, or nil when nothing of it is left.
    private static func part(_ part: Part, leavingOut keys: Set<String>) -> Part? {
        switch part {
        case .field(let field, _):
            return keys.contains(field.valueKey) ? nil : part
        case .choice(let inner):
            let kept = inner.compactMap { self.part($0, leavingOut: keys) }
            return kept.isEmpty ? nil : kept.count == 1 ? kept[0] : .choice(kept)
        case .optional(let inner):
            return .optional(parts(inner, leavingOut: keys))
        case .alternatives(let all):
            return .alternatives(all.map { parts($0, leavingOut: keys) })
        case .text, .counter:
            return part
        }
    }

    private static func trimTrailingSeparators(_ parts: inout [Part]) {
        guard case .text(let text) = parts.last else { return }
        parts.removeLast()
        var trimmed = text
        while let last = trimmed.unicodeScalars.last, separators.contains(last) {
            trimmed.unicodeScalars.removeLast()
        }
        if !trimmed.isEmpty { parts.append(.text(trimmed)) }
    }

    /// The keys of the required fields these values leave open; an optional part falls away
    /// and leaves no gap.
    static func gapKeys(in parts: [Part], values: [String: Value]) -> [String] {
        parts.flatMap { part -> [String] in
            switch part {
            case .field(let field, let format):
                return write(values[key(of: field, format: format)], for: field, format: format)
                    == nil ? [field.valueKey] : []
            case .choice(let inner):
                let open = inner.map { gapKeys(in: [$0], values: values) }
                return open.allSatisfy { !$0.isEmpty } ? (open.first ?? []) : []
            case .alternatives(let all):
                return all.first.map { gapKeys(in: $0, values: values) } ?? []
            case .text, .counter, .optional:
                return []
            }
        }
    }
}
