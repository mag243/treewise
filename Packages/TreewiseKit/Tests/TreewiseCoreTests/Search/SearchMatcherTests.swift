import Foundation
import Testing
import TreewiseCore

/// Which items meet a search (ADR 0202).
@Suite struct SearchMatcherTests {
    /// Thursday 24 December 2026, 12:00 in UTC, in a week that starts on Monday.
    private static let now = Date(timeIntervalSince1970: 1_798_113_600)
    private static let calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func file(
        _ name: String, kind: ItemKind = .file, daysAgo: Double? = nil, size: Int64? = nil
    ) -> FileItem {
        FileItem(
            id: FileItem.ID(name), name: name, kind: kind, volume: "disk",
            modified: daysAgo.map { Self.now.addingTimeInterval(-$0 * 86_400) }, size: size)
    }

    private func meets(_ item: FileItem, _ search: SearchCriteria) -> Bool {
        SearchMatcher(search, now: Self.now, calendar: Self.calendar).matches(item)
    }

    @Test(arguments: [
        ("acme", true), ("ACME", true), ("invoice 2025", true), ("2025 acme", true),
        ("acme 2024", false), ("  acme  ", true),
        ("*.pdf", true), ("*.PDF", true), ("*.png", false), ("inv*", true), ("2025-0?", true),
        ("2025-?", false), ("*acme*", true), ("a*e", false), ("*.pdf acme", true), ("*", true),
    ])
    func findsWordsAndWildcards(text: String, isFound: Bool) {
        #expect(
            meets(file("2025-03 Invoice Acme.pdf"), SearchCriteria(text: text)) == isFound)
    }

    @Test func aDotInAWildcardIsADot() {
        #expect(!meets(file("notes-pdf"), SearchCriteria(text: "*.pdf")))
    }

    @Test(arguments: [
        ("a.pdf", SearchKind.pdf), ("a.docx", .document), ("a.pages", .document),
        ("a.numbers", .spreadsheet), ("a.CSV", .spreadsheet), ("a.HEIC", .image),
        ("a.mov", .video), ("a.m4a", .audio),
    ])
    func tellsAKindByTheExtension(name: String, kind: SearchKind) {
        for asked in SearchKind.allCases {
            #expect(meets(file(name), SearchCriteria(kind: asked)) == (asked == kind))
        }
    }

    @Test func aFolderIsAFolderWhateverItsName() {
        let folder = file("Old.pdf", kind: .folder)
        #expect(meets(folder, SearchCriteria(kind: .folder)))
        #expect(!meets(folder, SearchCriteria(kind: .pdf)))
    }

    @Test(arguments: [
        (SearchDate.today, 0.1, true), (.today, 1, false), (.yesterday, 1, true),
        (.yesterday, 2, false), (.thisWeek, 3, true), (.thisWeek, 4, false),
        (.lastWeek, 4, true), (.lastWeek, 11, false), (.thisMonth, 23, true),
        (.thisMonth, 24, false), (.lastMonth, 24, true), (.lastMonth, 54, false),
        (.thisYear, 300, true), (.thisYear, 358, false), (.lastYear, 358, true),
        (.lastYear, 0, false),
    ])
    func findsByDateModified(date: SearchDate, daysAgo: Double, isFound: Bool) {
        #expect(meets(file("a", daysAgo: daysAgo), SearchCriteria(date: date)) == isFound)
    }

    @Test(arguments: [
        (Int64(0), SearchSize.underOneMB), (999_999, .underOneMB), (1_000_000, .oneToTenMB),
        (10_000_000, .tenToHundredMB), (100_000_000, .hundredMBToOneGB),
        (1_000_000_000, .overOneGB),
    ])
    func everySizeIsInOneRange(bytes: Int64, size: SearchSize) {
        for asked in SearchSize.allCases {
            #expect(meets(file("a", size: bytes), SearchCriteria(size: asked)) == (asked == size))
        }
    }

    @Test func whatIsUnknownMeetsNoFilterForIt() {
        #expect(!meets(file("a"), SearchCriteria(date: .thisYear)))
        #expect(!meets(file("a", kind: .folder), SearchCriteria(size: .underOneMB)))
    }

    @Test func everyConditionHasToHold() {
        let photo = file("Visit.jpg", daysAgo: 9, size: 4_800_000)
        let search = SearchCriteria(
            text: "visit", kind: .image, date: .thisYear, size: .oneToTenMB)
        #expect(meets(photo, search))
        #expect(!meets(photo, SearchCriteria(text: "visit", kind: .video)))
    }

    @Test func aSearchIsActiveWithTextOrAFilter() {
        #expect(!SearchCriteria().isActive)
        #expect(!SearchCriteria(text: "  ").isActive)
        #expect(SearchCriteria(text: "a").isActive)
        #expect(SearchCriteria(kind: .pdf).isActive)
        #expect(!SearchCriteria(text: "a").hasFilters)
    }

    @Test(arguments: [
        (SearchCriteria(text: "invoice"), 0),
        (SearchCriteria(kind: .pdf), 1),
        (SearchCriteria(text: "a", kind: .pdf, date: .thisYear), 2),
        (SearchCriteria(kind: .pdf, date: .thisYear, size: .overOneGB), 3),
    ])
    func countsTheFiltersThatAreOn(search: SearchCriteria, count: Int) {
        #expect(search.filterCount == count)
        #expect(search.hasFilters == (count > 0))
    }
}
