import AppKit
import TreewiseUI

/// The menu with the other folders a file may belong in, in the bar and in the review
/// (ADR 0186, ADR 0188): each by its whole path with the reason below it, the likeliest
/// first and none the default, then any other folder.
@MainActor
enum SmartFilingMenu {
    /// The menu for `entry`. `keepName` and `dismiss` are left out where nil.
    static func make(
        for entry: SmartFilingReviewModel.Entry,
        choose: @escaping @MainActor (SmartFilingDestination) -> Void,
        chooseFolder: @escaping @MainActor () -> Void,
        keepName: (@MainActor () -> Void)? = nil, dismiss: (@MainActor () -> Void)? = nil
    ) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let several = entry.proposal.several
        let others =
            several.isEmpty
            ? entry.proposal.destinations.filter { $0.folder != entry.destination?.folder }
            : several
        if !others.isEmpty {
            menu.addItem(
                .sectionHeader(
                    title: several.isEmpty
                        ? String(localized: "Other folders it might belong in")
                        : String(localized: "Choose one of these folders")))
            for destination in others {
                let item = ClosureMenuItem(SmartFilingText.path(destination)) {
                    choose(destination)
                }
                item.subtitle = SmartFilingText.reason(destination, sender: entry.proposal.sender)
                item.state = destination.folder == entry.destination?.folder ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        menu.addItem(
            ClosureMenuItem(String(localized: "Other Folder…"), handler: chooseFolder))
        let keeps = keepName != nil && entry.destination != nil
        if keeps || dismiss != nil { menu.addItem(.separator()) }
        if keeps, let keepName {
            menu.addItem(
                ClosureMenuItem(String(localized: "Keep the Name It Has"), handler: keepName))
        }
        if let dismiss {
            menu.addItem(
                ClosureMenuItem(
                    String(localized: "Don't Propose for This File"), handler: dismiss))
        }
        return menu
    }
}
