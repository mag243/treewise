import SwiftUI

/// The height a sheet's list needs to show whole: its content and the bars around it.
private struct SheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    /// On a sheet's list or form: tells the sheet how high it must be to show the list
    /// whole, with the bars above and beneath it.
    func reportsSheetHeight() -> some View {
        modifier(ReportsSheetHeight())
    }

    /// On a sheet's content: the sheet is as high as its list needs, up to the system's
    /// large sheet, and follows the list as it grows (ADR 0180). Where the width is
    /// compact a sheet keeps the system's size.
    func sheetFitsContent() -> some View {
        modifier(SheetFitsContent())
    }
}

private struct ReportsSheetHeight: ViewModifier {
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentSize.height + geometry.contentInsets.top
                    + geometry.contentInsets.bottom
            } action: { _, needed in
                height = needed
            }
            .preference(key: SheetHeightKey.self, value: height)
    }
}

private struct SheetFitsContent: ViewModifier {
    /// The part of the window's height the system's large sheet takes on the iPad, which a
    /// fitted sheet stays within.
    private static let largestPart = 0.76

    @State private var height: CGFloat?
    @State private var windowHeight: CGFloat?

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SheetHeightKey.self) { needed in
                height = needed > 0 ? needed : nil
            }
            .background { WindowHeight { windowHeight = $0 } }
            .frame(idealHeight: fitted)
            .presentationSizing(.form.fitted(horizontal: false, vertical: true))
    }

    /// The height the list needs, or the largest a sheet gets when it needs more.
    private var fitted: CGFloat? {
        guard let height else { return nil }
        guard let windowHeight else { return height }
        return min(height, windowHeight * Self.largestPart)
    }
}

/// Reports the height of the window scene a sheet is in, when the sheet shows and when
/// the scene's size changes.
private struct WindowHeight: UIViewRepresentable {
    let report: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.report = report
        probe.isUserInteractionEnabled = false
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.report = report
    }

    final class Probe: UIView {
        var report: (CGFloat) -> Void = { _ in }
        private var reported: CGFloat = 0

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let height = window?.windowScene?.coordinateSpace.bounds.height,
                height != reported
            else { return }
            reported = height
            // Told after this layout pass, as it changes the sheet's own size.
            DispatchQueue.main.async { [report] in report(height) }
        }
    }
}
