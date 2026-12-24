/// How large a file is, as a search can ask for it (ADR 0202). The ranges meet without
/// overlap and hold every size; a megabyte is 1,000,000 bytes, as the Size column counts.
public enum SearchSize: String, Sendable, CaseIterable {
    case underOneMB, oneToTenMB, tenToHundredMB, hundredMBToOneGB, overOneGB

    private static let megabyte: Int64 = 1_000_000

    /// Whether a file of `bytes` is in this range.
    func contains(_ bytes: Int64) -> Bool {
        let megabytes = bytes / Self.megabyte
        return switch self {
        case .underOneMB: megabytes < 1
        case .oneToTenMB: 1..<10 ~= megabytes
        case .tenToHundredMB: 10..<100 ~= megabytes
        case .hundredMBToOneGB: 100..<1_000 ~= megabytes
        case .overOneGB: megabytes >= 1_000
        }
    }
}
