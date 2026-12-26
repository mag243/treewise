import Testing
import TreewiseCore

/// What a typed path points at, and which name in it may be unfinished (ADR 0208).
@Suite struct TypedPathTests {
    private let home = "/Users/x"
    private let current = "/Users/x/Projects"

    private func resolve(_ text: String) -> String? {
        TypedPath.resolve(text, home: home, current: current)
    }

    @Test(arguments: [
        ("/Users/x/Documents", "/Users/x/Documents"),
        ("~", "/Users/x"),
        ("~/Documents", "/Users/x/Documents"),
        ("Treewise", "/Users/x/Projects/Treewise"),
        ("./Treewise/", "/Users/x/Projects/Treewise"),
        ("..", "/Users/x"),
        ("~/Documents/../Downloads", "/Users/x/Downloads"),
        ("/Users/x/Documents///", "/Users/x/Documents"),
        ("  /Volumes/T7  ", "/Volumes/T7"),
        ("/", "/"),
        ("/..", "/"),
    ])
    func resolvesATypedPath(text: String, path: String) {
        #expect(resolve(text) == path)
    }

    @Test(arguments: ["", "   ", "~someone/Documents"])
    func resolvesNothingForATextThatNamesNoPath(text: String) {
        #expect(resolve(text) == nil)
    }

    @Test(arguments: [
        ("~/Do", "~/", "Do"), ("tree", "", "tree"), ("~/", "~/", ""), ("..", "../", ""),
        ("Sources/..", "Sources/../", ""), ("/Users/x/de", "/Users/x/", "de"),
    ])
    func cutsTheNameThatMayBeUnfinishedOff(text: String, folders: String, name: String) {
        let cut = TypedPath.cut(text)
        #expect(cut.folders == folders)
        #expect(cut.name == name)
    }
}
