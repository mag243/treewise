import Testing

@testable import TreewiseCore

/// What Treewise does at launch about the Mac's file viewer setting (ADR 0177).
@Suite struct FileViewerCheckTests {
    private static let own = "me.example.treewise"

    private func check(wanted: Bool, named: String?, unasked: Bool = false) -> FileViewerCheck {
        FileViewerCheck.atLaunch(
            wanted: wanted, named: named, own: Self.own, restoresUnasked: unasked)
    }

    @Test func doesNothingWhileTheUserDidNotChooseIt() {
        #expect(check(wanted: false, named: nil) == .nothing)
        #expect(check(wanted: false, named: "com.example.other") == .nothing)
    }

    @Test func doesNothingWhileTheSettingNamesTreewise() {
        #expect(check(wanted: true, named: Self.own) == .nothing)
    }

    @Test func takesOverASettingThatNamesTreewiseUnchosen() {
        #expect(check(wanted: false, named: Self.own) == .adopt)
    }

    @Test func asksWhenTheSettingIsGone() {
        #expect(check(wanted: true, named: nil) == .ask(other: nil))
    }

    @Test func writesAgainUnaskedWhenTheUserChoseThat() {
        #expect(check(wanted: true, named: nil, unasked: true) == .writeAgain)
    }

    @Test func aSettingThatNamesFinderIsGone() {
        #expect(check(wanted: true, named: FileViewerCheck.finder) == .ask(other: nil))
        #expect(check(wanted: true, named: FileViewerCheck.finder, unasked: true) == .writeAgain)
    }

    @Test(arguments: [false, true])
    func alwaysAsksWhenAnotherAppIsNamed(unasked: Bool) {
        let other = "com.example.other"
        #expect(check(wanted: true, named: other, unasked: unasked) == .ask(other: other))
    }
}
