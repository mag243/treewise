import Foundation
import TreewiseCore
import TreewiseUI

/// The words of the search bar and its filters (ADR 0202, ADR 0212), the Mac's.
enum SearchText {
    static func title(of kind: SearchKind?) -> String {
        switch kind {
        case nil: String(localized: "Any Kind", comment: "Search filter")
        case .folder: String(localized: "Folder", comment: "List column")
        case .pdf: String(localized: "PDF", comment: "Search filter")
        case .document: String(localized: "Document", comment: "Search filter")
        case .spreadsheet: String(localized: "Spreadsheet", comment: "Search filter")
        case .image: String(localized: "Image", comment: "Search filter")
        case .video: String(localized: "Video", comment: "Search filter")
        case .audio: String(localized: "Audio", comment: "Search filter")
        }
    }

    static func title(of date: SearchDate?) -> String {
        switch date {
        case nil: String(localized: "Any Date", comment: "Search filter")
        case .today: String(localized: "Today", comment: "Search filter")
        case .yesterday: String(localized: "Yesterday", comment: "Search filter")
        case .thisWeek: String(localized: "This Week", comment: "Search filter")
        case .lastWeek: String(localized: "Last Week", comment: "Search filter")
        case .thisMonth: String(localized: "This Month", comment: "Search filter")
        case .lastMonth: String(localized: "Last Month", comment: "Search filter")
        case .thisYear: String(localized: "This Year", comment: "Search filter")
        case .lastYear: String(localized: "Last Year", comment: "Search filter")
        }
    }

    static func title(of size: SearchSize?) -> String {
        switch size {
        case nil: String(localized: "Any Size", comment: "Search filter")
        case .underOneMB: String(localized: "Under 1 MB", comment: "Search filter")
        case .oneToTenMB: String(localized: "1 to 10 MB", comment: "Search filter")
        case .tenToHundredMB: String(localized: "10 to 100 MB", comment: "Search filter")
        case .hundredMBToOneGB: String(localized: "100 MB to 1 GB", comment: "Search filter")
        case .overOneGB: String(localized: "Over 1 GB", comment: "Search filter")
        }
    }

    /// Filters, with how many are on when any is.
    static func filters(on count: Int) -> String {
        count > 0
            ? String(localized: "Filters (\(count))", comment: "Button, with how many are on")
            : String(localized: "Filters")
    }

    /// How many results show, and whether there may be more.
    static func count(_ count: Int, of content: TreewiseUI.TabContent) -> String {
        if content.isSearching { return String(localized: "\(count) results, still looking…") }
        if content.isCutShort { return String(localized: "The first \(count) results") }
        return String(localized: "\(count) results")
    }
}
