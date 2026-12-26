import XCTest

/// The name of a class shown to the user, as the title a menu item has until it gets one.
extension UIReviewChecks {
    /// The elements whose title, label or value is a class of the system's frameworks.
    static func codeNames(_ leaves: [Placed]) -> [UIReviewFinding] {
        leaves.compactMap { item in
            let element = item.snapshot
            let texts = [element.title, element.label, element.value as? String ?? ""]
            guard let name = texts.first(where: isClass) else { return nil }
            return finding("codeName", element, "shows the class name \(name)")
        }
    }

    private static func isClass(_ text: String) -> Bool {
        (text.hasPrefix("NS") || text.hasPrefix("UI")) && NSClassFromString(text) != nil
    }
}
