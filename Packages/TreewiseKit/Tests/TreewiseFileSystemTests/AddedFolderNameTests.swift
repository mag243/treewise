import Foundation
import Testing
import TreewiseFileSystem
import TreewiseTestSupport

/// The name an added folder goes by wherever it is listed (ADR 0119): the user's name for
/// it, else the name the Files app shows, as iCloud Drive for its folder in the container.
@Suite struct AddedFolderNameTests {
    private let folder: TempDirectory

    init() throws {
        folder = try TempDirectory()
    }

    /// A folder whose name on disk is not the name shown, as iCloud Drive's is not.
    private func drive() throws -> URL {
        let drive = folder.url("Drive.localized")
        try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true)
        return drive
    }

    #if os(macOS)
        /// iOS shows a `.localized` folder under its whole name.
        @Test func goesByTheNameTheSystemShows() throws {
            #expect(
                try LocalFileSystem.Locations.shownName(ofAdded: drive(), label: nil) == "Drive")
        }
    #endif

    @Test func goesByTheUsersNameWhenItHasOne() throws {
        #expect(
            try LocalFileSystem.Locations.shownName(ofAdded: drive(), label: "Work drive")
                == "Work drive")
    }
}
