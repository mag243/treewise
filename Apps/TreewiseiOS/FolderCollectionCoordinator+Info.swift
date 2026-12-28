import SwiftUI
import TreewiseCore
import UIKit

/// Info at the row it is about (ADR 0210): a popover from the row, and a sheet where the
/// width is compact. The rows are UIKit's, so the popover is presented from here.
extension FolderCollectionCoordinator: UIPopoverPresentationControllerDelegate {
    /// The width of the popover, enough for a date beside its label.
    private static let infoWidth: CGFloat = 380

    /// Presents the Info `content` asks for, unless it shows already.
    func showInfo(for content: FolderCollection, in view: UICollectionView) {
        guard let request = content.info, request.id != infoShown,
            let presenter = Self.presenter(from: view)
        else { return }
        infoShown = request.id
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        let isSheet = content.isCompact
        host.rootView = AnyView(
            InfoView(
                items: request.items,
                place: { [browser = content.browser] folder in
                    PathBar.crumbs(of: folder, in: browser).map(\.name).joined(separator: " ▸ ")
                },
                done: isSheet ? { [weak self, weak host] in self?.closeInfo(host) } : nil,
                heightChanged: { [weak host] height in
                    host?.preferredContentSize = CGSize(width: Self.infoWidth, height: height)
                }
            )
            .environment(\.fileIconLook, content.settings.fileIconLook))
        host.preferredContentSize = CGSize(width: Self.infoWidth, height: Self.infoWidth)
        host.modalPresentationStyle = isSheet ? .pageSheet : .popover
        host.sheetPresentationController?.detents = [.medium(), .large()]
        host.presentationController?.delegate = self
        if let popover = host.popoverPresentationController {
            let anchor = row(of: request.items, in: view) ?? view
            popover.sourceView = anchor
            popover.sourceRect = anchor.bounds
            popover.delegate = self
        }
        presenter.present(host, animated: true)
    }

    func presentationControllerDidDismiss(_ controller: UIPresentationController) {
        content?.closeInfo()
    }

    private func closeInfo(_ host: UIViewController?) {
        host?.dismiss(animated: true)
        content?.closeInfo()
    }

    /// The first of the items' rows in sight.
    private func row(of items: [FileItem], in view: UICollectionView) -> UIView? {
        let asked = Set(items.map(\.id))
        return view.indexPathsForVisibleItems.sorted()
            .first { item(at: $0).map { asked.contains($0.id) } ?? false }
            .flatMap(view.cellForItem)
    }

    /// The view controller in front of `view`'s window, which presents what comes next.
    static func presenter(from view: UIView) -> UIViewController? {
        guard var presenter = view.window?.rootViewController else { return nil }
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
            presenter = presented
        }
        return presenter
    }
}
