import Foundation
import UniformTypeIdentifiers

/// What the name of a folder says about it, without touching the item: whether it is a
/// package, and what its kind is called (ADR 0219).
enum PackageName {
    /// Whether a folder of this name is a package, by the types the system knows.
    static func isPackage(_ name: String) -> Bool { type(of: name) != nil }

    /// The kind of a package of this name, with a capital as the system writes it for an
    /// item; nil for another folder.
    static func kindText(of name: String) -> String? {
        type(of: name)?.localizedDescription.map {
            $0.prefix(1).localizedUppercase + $0.dropFirst()
        }
    }

    private static func type(of name: String) -> UTType? {
        let suffix = (name as NSString).pathExtension
        guard !suffix.isEmpty,
            let type = UTType(filenameExtension: suffix.lowercased(), conformingTo: .package),
            !type.isDynamic
        else { return nil }
        return type
    }
}
