import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import os

/// What the review overview needs from outside (ADR 0057).
public struct NameReviewDependencies: Sendable {
    /// Builds what a module may see of an item: its name, its facts and the names beside it.
    public typealias MakeRequest = @Sendable (FileItem, [FileItem]) async -> NameRequest
    /// Builds what a module that reads contents may see of a file: its facts and the
    /// declared contents of its first pages, without its name; nil for no file on this
    /// device (ADR 0059).
    public typealias MakeContentRequest =
        @Sendable (FileItem, Set<ModuleContentKind>, Int) async -> ContentRequest?
    /// Saves a pattern under a name; returns why not, or nil when it did (ADR 0068).
    public typealias SavePattern = @MainActor @Sendable (String, String) -> SavedPatterns.Problem?
    /// Gives a saved pattern another text.
    public typealias ChangeSavedPattern = @MainActor @Sendable (SavedPattern.ID, String) -> Void

    let operations: any FileOperating
    let host: any AddOnHosting
    let store: any FolderSettingsStoring
    /// The user's pattern for a folder without one.
    let defaultPattern: String
    /// What Approve All does with a name that holds personal data.
    let personalDataInNames: PersonalDataInNames
    let makeRequest: MakeRequest
    let makeContentRequest: MakeContentRequest
    /// What modules found in contents before, so a file is not read again (ADR 0059).
    let contentValues: (any ContentValuesKeeping)?
    /// The user's words and sender names, which add-ons read contents with (ADR 0159).
    let recognition: @MainActor @Sendable () -> RecognitionList
    /// Gives the files of a sender as the document writes it the user's own spelling, as a
    /// sender name in the Recognition list (ADR 0171).
    let keepSender: @MainActor @Sendable (_ inDocument: String, _ inNames: String) -> Void
    /// Whether add-ons may read documents' text: not before this Mac said they do (ADR
    /// 0161).
    let readsContents: @MainActor @Sendable () -> Bool
    /// The Mac's preferred languages, which documents are read in (ADR 0162).
    let preferredLanguages: @MainActor @Sendable () -> [String]
    /// What Settings decides for the add-ons across the app (ADR 0070), read when the
    /// review starts, so an answer given while its window opens counts (ADR 0161).
    let addOns: @MainActor @Sendable () -> AddOnPreferences
    /// The licence keys and the trials' dates, for paid modules (ADR 0071, ADR 0088).
    let licence: @MainActor @Sendable () -> LicenceContext
    /// The user's saved patterns (ADR 0068).
    let savedPatterns: @MainActor @Sendable () -> SavedPatterns
    let savePattern: SavePattern
    /// Gives a saved pattern another text.
    let changeSavedPattern: ChangeSavedPattern
    /// The user's folder structure templates, whose pattern a folder can go back to (ADR
    /// 0198).
    let folderTemplates: (any FolderTemplateStoring)?

    /// Creates the dependencies.
    public init(
        operations: any FileOperating, host: any AddOnHosting,
        store: any FolderSettingsStoring, defaultPattern: String,
        personalDataInNames: PersonalDataInNames = .leaveOutOfApproveAll,
        addOns: @autoclosure @escaping @MainActor @Sendable () -> AddOnPreferences =
            AddOnPreferences(),
        licence: @escaping @MainActor @Sendable () -> LicenceContext = { .none },
        savedPatterns: @escaping @MainActor @Sendable () -> SavedPatterns = { .examples() },
        savePattern: @escaping SavePattern = { _, _ in nil },
        changeSavedPattern: @escaping ChangeSavedPattern = { _, _ in },
        makeRequest: @escaping MakeRequest,
        makeContentRequest: @escaping MakeContentRequest = { _, _, _ in nil },
        contentValues: (any ContentValuesKeeping)? = nil,
        recognition: @escaping @MainActor @Sendable () -> RecognitionList = { RecognitionList() },
        keepSender: @escaping @MainActor @Sendable (String, String) -> Void = { _, _ in },
        readsContents: @escaping @MainActor @Sendable () -> Bool = { true },
        preferredLanguages: @escaping @MainActor @Sendable () -> [String] = {
            Locale.preferredLanguages
        },
        folderTemplates: (any FolderTemplateStoring)? = nil
    ) {
        self.folderTemplates = folderTemplates
        self.operations = operations
        self.host = host
        self.store = store
        self.defaultPattern = defaultPattern
        self.personalDataInNames = personalDataInNames
        self.makeRequest = makeRequest
        self.makeContentRequest = makeContentRequest
        self.contentValues = contentValues
        self.recognition = recognition
        self.keepSender = keepSender
        self.readsContents = readsContents
        self.preferredLanguages = preferredLanguages
        self.addOns = addOns
        self.licence = licence
        self.savedPatterns = savedPatterns
        self.savePattern = savePattern
        self.changeSavedPattern = changeSavedPattern
    }
}
