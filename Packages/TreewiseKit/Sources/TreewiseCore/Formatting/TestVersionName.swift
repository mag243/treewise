/// Names a version as About and the update window do (ADR 0201): `1.7.0`, or
/// `1.7.0 beta 2` for a test version, whose number the version itself does not have.
public enum TestVersionName {
    /// The name of test version `number` of `version`, or of the release without one.
    public static func text(version: String, number: String?) -> String {
        number.map { "\(version) beta \($0)" } ?? version
    }

    /// The name of `version` as an update: its download is at an address with its tag, such
    /// as `v1.7.0-beta.2`, which holds the number.
    public static func text(version: String, download: String) -> String {
        let start = "v\(version)-beta."
        let tag = download.split(separator: "/").first { $0.hasPrefix(start) }
        let number = tag.map { String($0.dropFirst(start.count)) }
        return text(version: version, number: number.flatMap(Int.init).map(String.init))
    }
}
