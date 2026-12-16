import AppKit
import OSLog
import TreewiseCore
import TreewiseFileSystem

/// Shows what another app asks Treewise to open (ADR 0177): Show in Finder while Treewise
/// is the Mac's file viewer, a folder dropped on the Dock icon, `open -a`. macOS sends the
/// same request for each, so a file is selected in its folder and a folder is opened.
@MainActor
enum OutsideOpener {
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "outside")

    /// Shows `urls`, each folder once. What is gone with its folder, or outside the folders
    /// this run may show (ADR 0019), opens nothing.
    static func open(_ urls: [URL]) {
        let reader = LocalFileSystem(locations: LaunchOptions.locations)
        let asked = urls.map { url -> OutsideRequest.Asked in
            let file = url.standardizedFileURL
            let parent = file.deletingLastPathComponent()
            return OutsideRequest.Asked(
                item: try? reader.currentItem(at: FileItem.ID(file.path)),
                parent: try? reader.currentItem(at: FileItem.ID(parent.path)))
        }
        let showings = OutsideRequest.showings(for: asked)
        logger.info("Asked to show \(urls.count) items, in \(showings.count) folders")
        let placement = AppServices.fileViewer.outsideOpensIn
        for showing in showings {
            AppServices.windows.show(showing, in: placement)
        }
    }
}
