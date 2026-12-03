import Foundation

/// The Recognition list as parts (ADR 0144, ADR 0159): one element, each field's words, each
/// kind's and the sender names a part, so two devices that change different fields keep
/// both.
extension RecognitionList {
    private enum Part {
        static let fieldPrefix = "field."
        static let kindPrefix = "kind."
        static let senders = "senders"
        static let inDocument = "document"
        static let inNames = "names"
    }

    /// The list as its one element and that element's parts.
    public var syncElements: [SyncElement: [String: JSONValue]] {
        var parts: [String: JSONValue] = [:]
        for field in Field.allCases {
            parts[Part.fieldPrefix + field.rawValue] = .array(
                words(for: field).map(JSONValue.string))
        }
        for kind in DocumentKind.allCases {
            parts[Part.kindPrefix + kind.rawValue] = .array(words(for: kind).map(JSONValue.string))
        }
        parts[Part.senders] = .array(
            senders.map {
                .object([
                    Part.inDocument: .string($0.inDocument), Part.inNames: .string($0.inNames),
                ])
            })
        return [.recognitionList: parts]
    }

    /// The list from its element's parts; a part that cannot be read, as a damaged record,
    /// stays as `current` has it.
    public init(
        syncElements elements: [SyncElement: [String: JSONValue]],
        keeping current: RecognitionList? = nil
    ) {
        self.init()
        let parts = elements[.recognitionList] ?? [:]
        for field in Field.allCases {
            let words = Self.words(parts[Part.fieldPrefix + field.rawValue])
            for word in words ?? current?.words(for: field) ?? [] { add(word, to: field) }
        }
        for kind in DocumentKind.allCases {
            let words = Self.words(parts[Part.kindPrefix + kind.rawValue])
            for word in words ?? current?.words(for: kind) ?? [] { add(word, to: kind) }
        }
        for sender in Self.senders(parts[Part.senders]) ?? current?.senders ?? [] {
            addSender(inDocument: sender.inDocument, inNames: sender.inNames)
        }
    }

    /// The words of a part, nil when it is missing or cannot be read.
    private static func words(_ value: JSONValue?) -> [String]? {
        guard case .array(let values)? = value else { return nil }
        let words = values.compactMap { value -> String? in
            if case .string(let word) = value { return word }
            return nil
        }
        return words.count == values.count ? words : nil
    }

    private static func senders(_ value: JSONValue?) -> [Sender]? {
        guard case .array(let values)? = value else { return nil }
        let senders = values.compactMap { value -> Sender? in
            guard case .object(let fields) = value,
                case .string(let document)? = fields[Part.inDocument],
                case .string(let names)? = fields[Part.inNames]
            else { return nil }
            return Sender(inDocument: document, inNames: names)
        }
        return senders.count == values.count ? senders : nil
    }
}
