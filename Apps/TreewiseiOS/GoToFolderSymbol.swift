import SwiftUI
import UIKit

/// Go to Folder's symbol, a folder with an arrow, wherever it stands (ADR 0213): the
/// system's from iOS 26, which added it, and a drawing of the app's own before.
enum GoToFolderSymbol {
    /// Its name, of a system symbol or else of an image of the app.
    static let name: String = {
        if #available(iOS 26.0, *) { return "arrow.forward.folder" }
        return "goToFolder"
    }()

    static var image: Image {
        if #available(iOS 26.0, *) { return Image(systemName: name) }
        return Image(name)
    }
}

/// Go to Folder with its symbol, for a button: `title` in a menu ends with an ellipsis.
struct GoToFolderLabel: View {
    var title: LocalizedStringKey = "Go to Folder"

    var body: some View {
        Label {
            Text(title)
        } icon: {
            GoToFolderSymbol.image
        }
    }
}
