import Foundation
import Observation
import TreewiseCore
import TreewiseModuleInterface

/// The Recognition list's editor (ADR 0159): what to look for on the left, by field, kind
/// of document and sender names; the user's words for the chosen one on the right, with
/// the add-on's own beside them. Changes go straight to the settings, which keep and sync
/// them.
@MainActor
@Observable
public final class RecognitionListModel {
    /// A part of the list the editor shows on its own.
    public enum Section: Hashable, Sendable {
        case field(RecognitionList.Field)
        case kind(DocumentKind)
        case senders
    }

    /// The sections by group, in the order the source list shows them.
    public static let groups: [(title: String.LocalizationValue, sections: [Section])] = [
        ("Fields", RecognitionList.Field.allCases.map(Section.field)),
        ("Kinds of document", DocumentKind.allCases.map(Section.kind)),
        ("Senders", [.senders]),
    ]

    private let settings: BrowserSettings
    private let builtIn: [String: RecognitionList]
    private let preferredLanguages: @MainActor () -> [String]
    /// The section shown.
    public var selected: Section = .field(.number)

    /// An editor of `settings`' list; `builtIn` the add-on's own words by language, shown
    /// beside for the Mac's `preferredLanguages` and English (ADR 0162).
    public init(
        settings: BrowserSettings, builtIn: [String: RecognitionList],
        preferredLanguages: @escaping @MainActor () -> [String] = { Locale.preferredLanguages }
    ) {
        self.settings = settings
        self.builtIn = builtIn
        self.preferredLanguages = preferredLanguages
    }

    /// The user's words of the section shown; none for the sender names.
    public var words: [String] { words(of: selected) }

    /// The languages shown, each with its switch: those of the Mac the add-on has words in,
    /// and English (ADR 0162).
    public var languages: [String] {
        DocumentLanguages.shown(known: Array(builtIn.keys), preferred: preferredLanguages())
    }

    /// The languages documents are read in.
    public var readLanguages: [String] {
        DocumentLanguages.inUse(
            known: Array(builtIn.keys), preferred: preferredLanguages(),
            turnedOff: settings.recognition.turnedOffLanguages)
    }

    /// Whether documents are read in `language`.
    public func isOn(_ language: String) -> Bool { readLanguages.contains(language) }

    /// Whether `language` can be turned off: not the last one on.
    public func canTurnOff(_ language: String) -> Bool {
        isOn(language) && readLanguages.count > 1
    }

    /// Whether `language` is shown as one of the Mac's, not only as English.
    public func isTheMacs(_ language: String) -> Bool {
        preferredLanguages().contains {
            $0.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
                .map(String.init) == language
        }
    }

    /// Turns reading in `language` on or off; the last one on stays on.
    public func setLanguage(_ language: String, on: Bool) {
        guard on || canTurnOff(language) else { return }
        settings.recognition.setLanguage(language, on: on)
    }

    /// A language's name in itself, as `Nederlands`, as a group of words is headed.
    public static func ownName(of language: String) -> String {
        let locale = Locale(identifier: language)
        let name = locale.localizedString(forLanguageCode: language) ?? language
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    /// The add-on's and Treewise's own words of the section shown in `language`, in grey
    /// beside the user's.
    public func builtInWords(in language: String) -> [String] {
        switch selected {
        case .field(let field): builtIn[language]?.words(for: field) ?? []
        case .kind(let kind): kind.words(in: language)
        case .senders: []
        }
    }

    /// How many words or names of the user's a section holds, for the source list.
    public func count(of section: Section) -> Int {
        section == .senders ? settings.recognition.senderCount : words(of: section).count
    }

    /// Adds a word to the section shown; false when it is empty or already there.
    @discardableResult
    public func add(_ word: String) -> Bool {
        switch selected {
        case .field(let field): settings.recognition.add(word, to: field)
        case .kind(let kind): settings.recognition.add(word, to: kind)
        case .senders: false
        }
    }

    /// Removes a word from the section shown.
    public func remove(_ word: String) {
        switch selected {
        case .field(let field): settings.recognition.remove(word, from: field)
        case .kind(let kind): settings.recognition.remove(word, from: kind)
        case .senders: break
        }
    }

    /// The sender names whose forms hold `search`, all of them for an empty search.
    public func senders(matching search: String) -> [RecognitionList.Sender] {
        let search = search.trimmingCharacters(in: .whitespaces)
        guard !search.isEmpty else { return settings.recognition.senders }
        return settings.recognition.senders.filter {
            $0.inDocument.localizedCaseInsensitiveContains(search)
                || $0.inNames.localizedCaseInsensitiveContains(search)
        }
    }

    /// Adds a sender name; false when either form is empty or the document's is there.
    @discardableResult
    public func addSender(inDocument: String, inNames: String) -> Bool {
        settings.recognition.addSender(inDocument: inDocument, inNames: inNames)
    }

    /// Removes the sender name of this document form.
    public func removeSender(inDocument: String) {
        settings.recognition.removeSender(inDocument: inDocument)
    }

    /// The whole list as a file to share.
    public func exported() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(settings.recognition)
    }

    /// Adds the words and sender names of a shared file that the list lacks; returns how
    /// many were added.
    ///
    /// Throws when the file is no Recognition list.
    @discardableResult
    public func importList(_ data: Data) throws -> Int {
        let other = try JSONDecoder().decode(RecognitionList.self, from: data)
        var list = settings.recognition
        let before = list.wordCount + list.senderCount
        for field in RecognitionList.Field.allCases {
            for word in other.words(for: field) { list.add(word, to: field) }
        }
        for kind in DocumentKind.allCases {
            for word in other.words(for: kind) { list.add(word, to: kind) }
        }
        for sender in other.senders {
            list.addSender(inDocument: sender.inDocument, inNames: sender.inNames)
        }
        settings.recognition = list
        return list.wordCount + list.senderCount - before
    }

    private func words(of section: Section) -> [String] {
        switch section {
        case .field(let field): settings.recognition.words(for: field)
        case .kind(let kind): settings.recognition.words(for: kind)
        case .senders: []
        }
    }
}
