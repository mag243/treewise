import Foundation
import Observation
import TreewiseCore

/// The settings of the browser windows (ADR 0022, ADR 0023). Every change is
/// kept in the store at once.
@MainActor
@Observable
public final class BrowserSettings {
    private enum Key {
        static let showsHiddenFiles = "showsHiddenFiles"
        static let showsExtensions = "showsExtensions"
        static let searchesSubfolders = "searchesSubfolders"
        static let expandsSidebarToOpenFolder = "expandsSidebarToOpenFolder"
        static let rowDensity = "rowDensity"
        static let fileIconLook = "fileIconLook"
        static let startFolder = "startFolder"
        static let doubleClickOpensIn = "doubleClickOpensIn"
        static let showsDetails = "showsDetails"
        static let showsGitStatus = "showsGitStatus"
        static let marksNamePatterns = "marksNamePatterns"
        static let marksTemplates = "marksTemplates"
        static let lastSession = "lastSession"
        static let favoriteFolders = "favoriteFolders"
        static let recentTargets = "recentTargets"
        static let recentFolders = "recentFolders"
        static let sidebarWidth = "sidebarWidth"
        static let tableColumns = "tableColumns"
        static let terminalApp = "terminalApp"
        static let checksSpellingWhileTyping = "checksSpellingWhileTyping"
        /// The single default pattern kept before the saved patterns, read when there
        /// is no list yet (ADR 0068).
        static let defaultNamePattern = "defaultNamePattern"
        static let savedPatterns = "savedPatterns"
        static let customCommands = "customCommands"
        static let recognition = "recognition"
        static let approvedCommands = "approvedCommands"
        static let addOns = "addOns"
        static let licenceKeys = "licenceKeys"
        static let licenceTrialStarts = "licenceTrialStarts"
        /// The one trial start of ADR 0071, forgotten since ADR 0088.
        static let oldLicenceTrialStart = "licenceTrialStart"
        static let personalDataInNames = "personalDataInNames"
        static let offersMissingFolders = "offersMissingFolders"
        static let showsNameReviewPanel = "nameReviewShowsPanel"
        static let showedContentsNotice = "showedContentsNotice"
        static let syncsSettings = "syncsSettings"
        static let syncLeavesOut = "syncLeavesOut"
        static let syncStartedHere = "syncStartedHere"
        /// Where 0.2 kept its one window (ADR 0024), read when there is no session.
        static let lastWindow = "lastWindow"
    }

    @ObservationIgnored private let store: any SettingsStoring

    /// Whether lists and the sidebar show hidden items.
    public var showsHiddenFiles: Bool {
        didSet { store.setSetting(String(showsHiddenFiles), for: Key.showsHiddenFiles) }
    }
    /// Whether a search looks in the folders below the one shown too (ADR 0202).
    public var searchesSubfolders: Bool {
        didSet { store.setSetting(String(searchesSubfolders), for: Key.searchesSubfolders) }
    }
    /// Whether names show their extension (`DisplayName`).
    public var showsExtensions: Bool {
        didSet { store.setSetting(String(showsExtensions), for: Key.showsExtensions) }
    }
    /// Whether the sidebar's tree opens down to the folder a tab shows.
    public var expandsSidebarToOpenFolder: Bool {
        didSet {
            store.setSetting(
                String(expandsSidebarToOpenFolder), for: Key.expandsSidebarToOpenFolder)
        }
    }
    /// How tall the list's rows are.
    public var rowDensity: RowDensity {
        didSet { store.setSetting(rowDensity.rawValue, for: Key.rowDensity) }
    }
    /// How files' icons look on the iPad and the iPhone (ADR 0151).
    public var fileIconLook: FileIconLook {
        didSet { store.setSetting(fileIconLook.rawValue, for: Key.fileIconLook) }
    }
    /// The folder a new window starts at; `nil` for home.
    public var startFolder: FileItem.ID? {
        didSet { store.setSetting(startFolder?.rawValue, for: Key.startFolder) }
    }
    /// Where a double-clicked folder opens: `.samePane` or `.otherPane`.
    public var doubleClickOpensIn: OpenPlacement {
        didSet {
            store.setSetting(
                doubleClickOpensIn == .otherPane ? "otherPane" : "samePane",
                for: Key.doubleClickOpensIn)
        }
    }

    /// Whether windows show the details pane at their right (M5b).
    public var showsDetails: Bool {
        didSet { store.setSetting(String(showsDetails), for: Key.showsDetails) }
    }
    /// Whether items show their git state, and the status bar the branch (ADR 0149).
    public var showsGitStatus: Bool {
        didSet { store.setSetting(String(showsGitStatus), for: Key.showsGitStatus) }
    }
    /// Whether folders with a name pattern of their own are marked (ADR 0195).
    public var marksNamePatterns: Bool {
        didSet { store.setSetting(String(marksNamePatterns), for: Key.marksNamePatterns) }
    }
    /// Whether folders linked to a template are marked (ADR 0206).
    public var marksTemplates: Bool {
        didSet { store.setSetting(String(marksTemplates), for: Key.marksTemplates) }
    }

    /// The bundle identifier of the terminal Open in Terminal uses (ADR 0052);
    /// `nil` for the system's Terminal.
    public var terminalApp: String? {
        didSet { store.setSetting(terminalApp, for: Key.terminalApp) }
    }

    /// Whether a name being typed shows its misspelled words (ADR 0084); off, a name's
    /// spelling is checked only when the user asks.
    public var checksSpellingWhileTyping: Bool {
        didSet {
            store.setSetting(
                String(checksSpellingWhileTyping), for: Key.checksSpellingWhileTyping)
        }
    }

    /// The user's named patterns, one of them the default (ADR 0068). A change the user
    /// makes is told to `savedPatternsChanged`; one taken over from another device is not.
    public var savedPatterns: SavedPatterns {
        didSet {
            store.setSetting(Self.json(savedPatterns), for: Key.savedPatterns)
            if !isTakingOver, oldValue != savedPatterns {
                savedPatternsChanged?(oldValue, savedPatterns)
            }
        }
    }
    /// Told each change the user makes to the saved patterns, with what they were, for the
    /// sync to record (ADR 0144).
    @ObservationIgnored public var savedPatternsChanged: ((SavedPatterns, SavedPatterns) -> Void)?
    /// Whether a change comes from another device, so it is not told back.
    @ObservationIgnored var isTakingOver = false

    /// The user's own commands, run in the terminal, one of them the default (ADR 0155). A
    /// change the user makes is told to `customCommandsChanged`; one taken over from another
    /// device is not.
    public var customCommands: CustomCommands {
        didSet {
            store.setSetting(Self.json(customCommands), for: Key.customCommands)
            approvedCommands.follow(oldValue, to: customCommands, madeHere: !isTakingOver)
            if !isTakingOver, oldValue != customCommands {
                customCommandsChanged?(oldValue, customCommands)
            }
        }
    }
    /// Told each change the user makes to the commands, with what they were, for the sync to
    /// record (ADR 0144).
    @ObservationIgnored public var customCommandsChanged:
        ((CustomCommands, CustomCommands) -> Void)?

    /// The user's words and sender names that add-ons read documents with, for the whole
    /// Mac (ADR 0159). A change the user makes is told to `recognitionChanged`; one taken
    /// over from another device is not.
    public var recognition: RecognitionList {
        didSet {
            store.setSetting(Self.json(recognition), for: Key.recognition)
            if !isTakingOver, oldValue != recognition { recognitionChanged?(oldValue, recognition) }
        }
    }
    /// Told each change the user makes to the Recognition list, with what it was, for the
    /// sync to record (ADR 0144).
    @ObservationIgnored public var recognitionChanged: ((RecognitionList, RecognitionList) -> Void)?

    /// The texts of the commands this Mac has seen, kept here and never synced (ADR 0155).
    var approvedCommands: ApprovedCommands {
        didSet { store.setSetting(Self.json(approvedCommands), for: Key.approvedCommands) }
    }

    /// Whether folder settings, saved patterns and templates sync through the cloud drives
    /// (ADR 0144); on unless turned off.
    public var syncsSettings: Bool {
        didSet { store.setSetting(String(syncsSettings), for: Key.syncsSettings) }
    }
    /// The paths of drives the user left out of syncing, which would take part of
    /// themselves (ADR 0144).
    public var syncLeavesOut: Set<String> {
        didSet { store.setSetting(Self.json(syncLeavesOut.sorted()), for: Key.syncLeavesOut) }
    }
    /// The paths of drives where the user started syncing from this iPad or iPhone, which
    /// makes the visible sync folder there (ADR 0144).
    public var syncStartedHere: Set<String> {
        didSet {
            store.setSetting(Self.json(syncStartedHere.sorted()), for: Key.syncStartedHere)
        }
    }

    /// What the user chose for the add-ons across the app (ADR 0070).
    public var addOns: AddOnPreferences {
        didSet {
            store.setSetting(Self.json(addOns), for: Key.addOns)
        }
    }

    /// The licence keys the user entered, which the closed modules check (ADR 0071).
    public var licenceKeys: [String] {
        didSet {
            store.setSetting(Self.json(licenceKeys), for: Key.licenceKeys)
        }
    }

    /// When the user started each paid add-on's trial, by its id, as ISO 8601, kept here
    /// and in the keychain (ADR 0071, ADR 0088).
    public var licenceTrialStarts: [String: String] {
        didSet {
            store.setSetting(Self.json(licenceTrialStarts), for: Key.licenceTrialStarts)
        }
    }

    /// The pattern a folder without one of its own gets when the user asks for it, or
    /// when names are suggested for selected files there (ADR 0057): the saved default.
    public var defaultNamePattern: String { savedPatterns.defaultPattern.text }

    /// What Approve All does with a proposed name that holds personal data (ADR 0060).
    public var personalDataInNames: PersonalDataInNames {
        didSet { store.setSetting(personalDataInNames.rawValue, for: Key.personalDataInNames) }
    }

    /// Whether the name review shows its panel beside the list.
    public var showsNameReviewPanel: Bool {
        didSet { store.setSetting(String(showsNameReviewPanel), for: Key.showsNameReviewPanel) }
    }
    /// Whether this Mac told the user that an add-on reads documents' text (ADR 0161);
    /// kept here and never synced, as each Mac reads its own files.
    public var showedContentsNotice: Bool {
        get { store.setting(Key.showedContentsNotice) == "true" }
        set { store.setSetting(String(newValue), for: Key.showedContentsNotice) }
    }

    /// Whether a year's folder offers, in its bar, the folders of the year before it lacks
    /// (ADR 0102); off, Add Missing Folders… still offers them.
    public var offersMissingFolders: Bool {
        didSet {
            store.setSetting(String(offersMissingFolders), for: Key.offersMissingFolders)
        }
    }

    /// The Favorites the user chose, as JSON (ADR 0050); `nil` until the first
    /// change, while the provider's built-in favorites show.
    public var favoriteFolders: [FileItem.ID]? {
        didSet {
            store.setSetting(
                favoriteFolders.flatMap { Self.json($0.map(\.rawValue)) }, for: Key.favoriteFolders)
        }
    }

    /// The folders items were last moved or copied into, this device's own (ADR 0147).
    public var recentTargets: RecentTargets {
        didSet {
            store.setSetting(
                Self.json(recentTargets.folders.map(\.rawValue)), for: Key.recentTargets)
        }
    }

    /// The folders a window showed last, this Mac's own (ADR 0205).
    public var recentFolders: RecentFolders {
        didSet {
            let folders = recentFolders.folders.map(\.rawValue)
            store.setSetting(folders.isEmpty ? nil : Self.json(folders), for: Key.recentFolders)
        }
    }

    /// The sidebar width the user last dragged to, for a new window (ADR 0093); nil before
    /// a drag.
    public var sidebarWidth: Double? {
        didSet { store.setSetting(sidebarWidth.map { String($0) }, for: Key.sidebarWidth) }
    }

    /// Which of the iPad table's columns show and how wide they are (ADR 0125).
    public var tableColumns: TableColumnLayout {
        didSet { store.setSetting(Self.json(tableColumns), for: Key.tableColumns) }
    }

    /// The windows and tabs, for the next launch to restore (ADR 0038); kept
    /// as JSON, and not observed, as it changes with every folder shown. A
    /// session without windows is not kept, so the one before it stays.
    public var lastSession: SessionSnapshot? {
        get {
            if let session = decoded(SessionSnapshot.self, at: Key.lastSession) { return session }
            return decoded(WindowSnapshot.self, at: Key.lastWindow).map(SessionSnapshot.init)
        }
        set {
            guard let newValue, !newValue.groups.isEmpty, let json = Self.json(newValue) else {
                return
            }
            store.setSetting(json, for: Key.lastSession)
        }
    }

    /// Reads the settings from `store`; a missing value is its default.
    public init(store: any SettingsStoring) {
        self.store = store
        showsHiddenFiles = store.setting(Key.showsHiddenFiles) == "true"
        searchesSubfolders = store.setting(Key.searchesSubfolders) == "true"
        showsExtensions = store.setting(Key.showsExtensions) != "false"
        expandsSidebarToOpenFolder = store.setting(Key.expandsSidebarToOpenFolder) != "false"
        rowDensity = Self.choice(at: Key.rowDensity, in: store) ?? .medium
        fileIconLook = Self.choice(at: Key.fileIconLook, in: store) ?? .pageWithLabel
        startFolder = store.setting(Key.startFolder).map { FileItem.ID($0) }
        doubleClickOpensIn =
            store.setting(Key.doubleClickOpensIn) == "otherPane" ? .otherPane : .samePane
        showsDetails = store.setting(Key.showsDetails) == "true"
        showsGitStatus = store.setting(Key.showsGitStatus) != "false"
        (marksNamePatterns, marksTemplates) = Self.storedMarks(in: store)
        showsNameReviewPanel = Self.isOn(store.setting(Key.showsNameReviewPanel))
        terminalApp = store.setting(Key.terminalApp)
        checksSpellingWhileTyping = store.setting(Key.checksSpellingWhileTyping) == "true"
        savedPatterns = Self.storedPatterns(in: store)
        (customCommands, approvedCommands) = Self.storedCommands(in: store)
        recognition =
            Self.decoded(RecognitionList.self, at: Key.recognition, in: store) ?? RecognitionList()
        licenceKeys = Self.decoded([String].self, at: Key.licenceKeys, in: store) ?? []
        licenceTrialStarts =
            Self.decoded([String: String].self, at: Key.licenceTrialStarts, in: store) ?? [:]
        store.setSetting(nil, for: Key.oldLicenceTrialStart)
        addOns =
            Self.decoded(AddOnPreferences.self, at: Key.addOns, in: store) ?? AddOnPreferences()
        personalDataInNames =
            Self.choice(at: Key.personalDataInNames, in: store) ?? .leaveOutOfApproveAll
        favoriteFolders = Self.folders(at: Key.favoriteFolders, in: store)
        recentTargets = RecentTargets(
            folders: Self.folders(at: Key.recentTargets, in: store) ?? [])
        recentFolders = RecentFolders(folders: Self.folders(at: Key.recentFolders, in: store) ?? [])
        sidebarWidth = store.setting(Key.sidebarWidth).flatMap(Double.init)
        tableColumns =
            Self.decoded(TableColumnLayout.self, at: Key.tableColumns, in: store)
            ?? TableColumnLayout()
        offersMissingFolders = store.setting(Key.offersMissingFolders) != "false"
        syncsSettings = store.setting(Key.syncsSettings) != "false"
        syncLeavesOut = Self.names(at: Key.syncLeavesOut, in: store)
        syncStartedHere = Self.names(at: Key.syncStartedHere, in: store)
    }

    private func decoded<Value: Decodable>(_ type: Value.Type, at key: String) -> Value? {
        Self.decoded(type, at: key, in: store)
    }

    /// The folder a new window starts at: the chosen one when `lookUp` finds
    /// it and it is a folder, else `home`. `lookUp` returns `nil` for an item
    /// that is gone or outside the boundary.
    public func startFolder(home: FileItem.ID, lookUp: (FileItem.ID) -> FileItem?) -> FileItem.ID {
        guard let startFolder, lookUp(startFolder)?.isContainer == true else { return home }
        return startFolder
    }
}

extension BrowserSettings {
    /// The saved patterns kept, or a list made from the one default pattern kept before
    /// there were saved patterns, or the examples.
    fileprivate static func storedPatterns(in store: any SettingsStoring) -> SavedPatterns {
        decoded(SavedPatterns.self, at: Key.savedPatterns, in: store)
            ?? store.setting(Key.defaultNamePattern).map { SavedPatterns(keeping: $0) }
            ?? .examples()
    }

    /// Whether folders with a pattern and those linked to a template are marked, each unless
    /// it was turned off.
    fileprivate static func storedMarks(
        in store: any SettingsStoring
    ) -> (patterns: Bool, templates: Bool) {
        (
            store.setting(Key.marksNamePatterns) != "false",
            store.setting(Key.marksTemplates) != "false"
        )
    }

    /// The commands kept and the texts seen of them; with none kept, or none that can be
    /// read, none is seen, so a damaged record asks rather than runs.
    fileprivate static func storedCommands(
        in store: any SettingsStoring
    ) -> (CustomCommands, ApprovedCommands) {
        let commands =
            decoded(CustomCommands.self, at: Key.customCommands, in: store) ?? CustomCommands()
        let approved =
            decoded(ApprovedCommands.self, at: Key.approvedCommands, in: store)
            ?? ApprovedCommands()
        return (commands, approved)
    }

    /// The folders kept under `key`, nil when none were.
    fileprivate static func folders(at key: String, in store: any SettingsStoring)
        -> [FileItem.ID]?
    {
        decoded([String].self, at: key, in: store)?.map { FileItem.ID($0) }
    }
}
