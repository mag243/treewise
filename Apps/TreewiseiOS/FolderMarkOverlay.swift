import SwiftUI
import TreewiseUI

extension View {
    /// Puts the mark of `kind` at the bottom right of a folder's icon, as on the Mac
    /// (ADR 0210); nothing for `nil`.
    func folderMark(_ kind: FolderMark.Kind?) -> some View {
        modifier(FolderMarkOverlay(kind: kind))
    }

    /// Lets VoiceOver read at a folder's name what its mark means, as the Mac's tooltip says.
    @ViewBuilder func saysFolderMark(_ mark: FolderMark?) -> some View {
        if let text = IconMarks(folder: mark).folderText(locale: .autoupdatingCurrent) {
            accessibilityValue(Text(verbatim: text))
        } else {
            self
        }
    }
}

/// A folder's icon with its mark. The mark's ring and picture are cut out of the icon, so the
/// row's own background shows in them, also where it is highlighted.
private struct FolderMarkOverlay: ViewModifier {
    /// How far the mark reaches past the icon's corner, as a part of its side.
    private static let overhangRatio: CGFloat = 0.2

    let kind: FolderMark.Kind?
    /// The mark's side, following the text size as the icon does.
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 13
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if let kind {
            content
                .overlay(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: side * FolderMarkPicture.outerRadiusShare)
                        .frame(width: side, height: side)
                        .offset(overhang)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
                .overlay(alignment: .bottomTrailing) {
                    MarkedSquare(parts: FolderMarkPicture.parts(of: kind))
                        .fill(grey, style: FillStyle(eoFill: true))
                        .padding(side * FolderMarkPicture.ringShare)
                        .frame(width: side, height: side)
                        .offset(overhang)
                }
        } else {
            content
        }
    }

    private var overhang: CGSize {
        CGSize(width: side * Self.overhangRatio, height: side * Self.overhangRatio)
    }

    private var grey: Color {
        Color(
            white: colorScheme == .dark
                ? FolderMarkPicture.grey.dark : FolderMarkPicture.grey.light)
    }
}

/// A rounded square with the parts of a picture cut out of it.
private struct MarkedSquare: Shape {
    /// The parts, as shares of the square's side from its top left.
    let parts: [CGRect]

    func path(in rect: CGRect) -> Path {
        let radius = rect.width * FolderMarkPicture.radiusShare
        var path = Path(roundedRect: rect, cornerRadius: radius)
        for part in parts {
            path.addRect(
                CGRect(
                    x: rect.minX + rect.width * part.minX,
                    y: rect.minY + rect.height * part.minY,
                    width: rect.width * part.width, height: rect.height * part.height))
        }
        return path
    }
}
