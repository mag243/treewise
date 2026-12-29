import SwiftUI

/// ⇧⌘G for Go to Folder (ADR 0213). The system's Find Previous has the same keys, and before
/// iPadOS 26 two commands with the same keys make the system leave out all of Treewise's
/// menus. There the window has the keys, outside the menus; from iPadOS 26 on, the Go menu.
enum GoToFolderKey {
    static let key: KeyEquivalent = "g"
    static let modifiers: EventModifiers = [.command, .shift]

    /// The Go menu's shortcut, where the menu may have it.
    static var inMenu: KeyboardShortcut? {
        if #available(iOS 26.0, *) { KeyboardShortcut(key, modifiers: modifiers) } else { nil }
    }
}

/// Gives the window the keys where the Go menu cannot have them.
struct GoToFolderKeyInWindow: ViewModifier {
    let window: BrowserWindow

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
        } else {
            content.background {
                Button("Go to Folder…") {
                    if !window.isPresenting { window.goToFolder() }
                }
                .keyboardShortcut(GoToFolderKey.key, modifiers: GoToFolderKey.modifiers)
                // Hidden and not only clear, or VoiceOver finds it in the middle of the window.
                .hidden()
            }
        }
    }
}
