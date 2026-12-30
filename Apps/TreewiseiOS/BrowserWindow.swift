import Foundation
import Observation
import SwiftUI
import TreewiseUI

/// One Treewise window (ADR 0134): its own browser over the added folders, with its folder,
/// history and selection, and what it asks or says, which only this window shows. The
/// added folders, the clipboard and undo are the app's, in `Locations`.
@MainActor
@Observable
final class BrowserWindow {
    /// The browser; `nil` while no folder is added.
    var browser: BrowserState?
    /// Asks what to do with a name taken, for this window's operations.
    let conflicts = ConflictQuestions()
    /// Why the last drop on this window was refused as it landed, for an alert (ADR 0047,
    /// amended).
    var dropRefusal: String?
    /// Why the last folder this window added could not be added, for an alert.
    var addFailure: String?
    /// The location this window asks the name of (ADR 0119).
    var naming: LocationNaming?
    /// Whether the folder view shows a sheet, an alert or Quick Look (ADR 0135).
    var isFolderPresenting = false
    /// Whether the window's shell shows Settings or the folder picker (ADR 0135).
    var isShellPresenting = false
    /// How many times Find was chosen; each time the folder view gives the search field the
    /// keyboard (ADR 0135).
    var findRequests = 0
    /// Which columns the window shows, which Show Sidebar changes (ADR 0135).
    var columnVisibility = NavigationSplitViewVisibility.automatic
    /// The screen shown where the sidebar and the folder are one stack, as on the iPhone
    /// (ADR 0132): the folder, until the user goes back to the locations.
    var compactColumn = NavigationSplitViewColumn.detail
    /// Whether the width is compact, where the sidebar is a screen of its own.
    var isCompact = false
    /// What Go to Folder's sheet over the folder shows, if it is open (ADR 0213).
    var goingToFolder: GoToFolderSearch?
    /// How many times Go to Folder was chosen while the sidebar shows, which gives its field
    /// the keyboard.
    var goToFolderRequests = 0
    /// Makes a use of Go to Folder in this window, with a text typed; none without a browser.
    @ObservationIgnored var makeGoToFolder: ((String) -> GoToFolderSearch?)?
    /// How many times the File menu's New Folder was chosen; each time the folder view asks
    /// for a name (ADR 0135).
    var newFolderRequests = 0

    /// Whether the window shows a sheet or an alert, when the menus' commands and the
    /// list's keys act on nothing behind it (ADR 0135).
    var isPresenting: Bool {
        isFolderPresenting || isShellPresenting || goingToFolder != nil || conflicts.question != nil
            || dropRefusal != nil || addFailure != nil || naming != nil
    }

    /// Whether the sidebar shows, beside the folder or as the screen shown.
    var showsSidebar: Bool {
        isCompact ? compactColumn == .sidebar : columnVisibility != .detailOnly
    }

    /// Whether a folder shows: on the iPhone the first screen takes its place.
    var showsFolder: Bool { !isCompact || compactColumn != .sidebar }

    /// Shows the favorites and locations: the sidebar, or the first screen (ADR 0213).
    func goHome() {
        if isCompact { compactColumn = .sidebar } else { columnVisibility = .all }
    }

    /// Goes to the sidebar's field where the sidebar shows, else opens the sheet over the
    /// folder, with `text` typed.
    func goToFolder(_ text: String = "") {
        if showsSidebar, text.isEmpty {
            goToFolderRequests += 1
        } else {
            goingToFolder = makeGoToFolder?(text)
        }
    }

    /// Where the window opens, until its browser is made: as it was when it was last
    /// shown, or at a folder asked for; `nil` opens it where the last window left off.
    @ObservationIgnored var opening: WindowSnapshot?

    init(opening: WindowSnapshot?) {
        self.opening = opening
    }
}
