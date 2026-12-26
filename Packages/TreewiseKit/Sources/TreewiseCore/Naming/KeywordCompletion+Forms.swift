/// The short and the long form of a keyword and its formats: the list offers the short one
/// and goes on in the long one when that is typed (ADR 0209).
extension CompletionKeyword {
    /// The keyword in the form that starts with `typed`, in lower case, the short one first.
    func startingWith(_ typed: String) -> CompletionKeyword? {
        if name.lowercased().hasPrefix(typed) { return self }
        guard let longName, longName.lowercased().hasPrefix(typed) else { return nil }
        return named(longName, formats: formats)
    }

    /// The keyword with the formats that follow `typed`, written so; nil when `typed` is no
    /// name of it. After a source no other source follows.
    func followed(as typed: String) -> CompletionKeyword? {
        if name.lowercased() == typed { return self }
        if longName?.lowercased() == typed { return named(typed, formats: formats) }
        guard sourcedNames.contains(typed) else { return nil }
        let plain = formats.filter { !sourcedNames.contains("\(name):\($0.format)") }
        return named(typed, formats: plain)
    }

    private func named(_ name: String, formats: [CompletionFormat]) -> CompletionKeyword {
        CompletionKeyword(
            name: name, letter: letter, formats: formats, what: what, example: example,
            offAddOn: offAddOn)
    }
}

extension CompletionFormat {
    /// The format in the form that starts with `typed`, in lower case, the short one first.
    func startingWith(_ typed: String) -> CompletionFormat? {
        if format.lowercased().hasPrefix(typed) { return self }
        guard let longForm, longForm.lowercased().hasPrefix(typed) else { return nil }
        return CompletionFormat(longForm, what: what, example: example)
    }
}

extension KeywordCompletion {
    /// The keyword with formats that `name`, in lower case, is a form of, written as `name`.
    static func keyword(named name: String, in keywords: [CompletionKeyword])
        -> CompletionKeyword?
    {
        keywords.lazy.filter { !$0.formats.isEmpty }.compactMap { $0.followed(as: name) }.first
    }
}
