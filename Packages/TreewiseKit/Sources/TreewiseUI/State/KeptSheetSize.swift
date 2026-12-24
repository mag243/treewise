import CoreGraphics

/// The size the user gave a sheet that can be made larger, kept on this Mac under `key`.
@MainActor
public struct KeptSheetSize {
    private static let separator: Character = "x"

    private let key: String
    private let store: any SettingsStoring

    public init(key: String, store: any SettingsStoring) {
        self.key = key
        self.store = store
    }

    /// The size to open with: the one kept, no larger than `most`, which the screen has room
    /// for, and never smaller than `least`, which the contents need. The first time it is
    /// `first`, or else `least`.
    public func opening(least: CGSize, most: CGSize, first: CGSize? = nil) -> CGSize {
        guard let size = kept ?? first else { return least }
        return CGSize(
            width: max(least.width, min(size.width, most.width)),
            height: max(least.height, min(size.height, most.height)))
    }

    /// Keeps `size` for the next time.
    public func keep(_ size: CGSize) {
        store.setSetting(
            "\(Int(size.width.rounded()))\(Self.separator)\(Int(size.height.rounded()))", for: key)
    }

    private var kept: CGSize? {
        let sides = (store.setting(key) ?? "").split(separator: Self.separator).compactMap {
            Int($0)
        }
        guard sides.count == 2 else { return nil }
        return CGSize(width: sides[0], height: sides[1])
    }
}
