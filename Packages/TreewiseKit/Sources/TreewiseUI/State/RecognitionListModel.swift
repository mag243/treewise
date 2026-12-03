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
    private let builtIn: RecognitionList
    /// The section shown.
    public var selected: Section = .field(.number)

    /// An editor of `settings`' list; `builtIn` the add-on's own words, shown beside.
    public init(settings: BrowserSettings, builtIn: RecognitionList) {
        self.settings = settings
        self.builtIn = builtIn
    }

    /// The user's words of the section shown; none for the sender names.
    public var words: [String] { words(of: selected) }

    /// The add-on's and Treewise's own words of the section shown, in grey beside.
    public var builtInWords: [String] {
        switch selected {
        case .field(let field): builtIn.words(for: field)
        case .kind(let kind): kind.allWords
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
