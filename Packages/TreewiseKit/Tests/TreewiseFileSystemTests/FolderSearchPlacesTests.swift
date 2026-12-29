import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem

/// Where Go to Folder looks, and what it leaves out (ADR 0205).
@Suite struct FolderSearchPlacesTests {
    private let places = FolderSearchPlaces(
        home: "/Users/me", homeFolders: ["Documents", "Library", ".config", "Projects"],
        cloud: [
            "/Users/me/Library/CloudStorage/Dropbox", "/Users/me/Library/Mobile Documents/Docs",
        ],
        volumes: ["/", "/Volumes/Backup"])

    @Test func theUsersOwnFoldersTheCloudAndOtherDrivesAreSearched() {
        #expect(
            places.roots == [
                "/Users/me/Documents", "/Users/me/Projects",
                "/Users/me/Library/CloudStorage/Dropbox",
                "/Users/me/Library/Mobile Documents/Docs", "/Volumes/Backup",
            ])
    }

    @Test(arguments: [
        "/Users/me/Documents/Letters", "/Users/me/Library/CloudStorage/Dropbox/Shared",
        "/Volumes/Backup/2025", "/Users/me/Documents",
    ])
    func aFolderOfTheUserIsOffered(path: String) {
        #expect(places.offers(path))
    }

    @Test(arguments: [
        "/Users/me/Library/Caches", "/Users/me/Documents/.git/hooks", "/Users/me/.config/a",
        "/Volumes/Backup/Tool.app/Contents/Resources", "/System/Library", "/Users/me/DocumentsOld",
        "/Volumes/Backup/Library.photoslibrary/originals",
    ])
    func whatIsHiddenOrTheSystemsIsLeftOut(path: String) {
        #expect(!places.offers(path))
    }
}

#if os(macOS)
    /// What Go to Folder asks Spotlight, which looks for folders on the Mac alone.
    @Suite struct SpotlightFoldersTests {
        @Test func aSearchWaitsForAPieceOfTwoLetters() {
            #expect(SpotlightFolders.predicate(for: FolderQuery("")) == nil)
            #expect(SpotlightFolders.predicate(for: FolderQuery("a")) == nil)
            #expect(SpotlightFolders.predicate(for: FolderQuery("a b")) == nil)
            #expect(SpotlightFolders.predicate(for: FolderQuery("26")) != nil)
        }

        /// Spotlight raises an exception for a compound of one part.
        @Test func onePieceMakesNoCompoundOfOne() throws {
            for text in ["invoices", "a invoices", "26 invoices", "it's*"] {
                let whole = try #require(
                    SpotlightFolders.predicate(for: FolderQuery(text)) as? NSCompoundPredicate)
                for case let part as NSCompoundPredicate in whole.subpredicates {
                    #expect(part.subpredicates.count > 1)
                }
            }
        }

        @Test func aStarTypedIsAStar() throws {
            let whole = try #require(
                SpotlightFolders.predicate(for: FolderQuery("a*b")) as? NSCompoundPredicate)
            #expect("\(whole)".contains("\\\\*") || "\(whole)".contains("\\*"))
        }
    }
#endif

/// The folders of a confined run, which Spotlight does not know, found by looking.
@Suite struct WalkedFoldersTests {
    @Test func foldersBelowTheRootsAreFoundByTheirNames() async throws {
        let directory = try TempDirectory()
        for path in ["2026/Invoices", "2025/Invoices", ".hidden/Invoices", "Letters"] {
            try FileManager.default.createDirectory(
                at: directory.url.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        let finder = WalkedFolders(roots: [directory.url])
        func found(_ text: String) async -> Set<String> {
            // The temporary folder's own way may hold a piece, so only what is below counts.
            Set(
                await finder.folders(matching: FolderQuery(text)).map {
                    $0.rawValue.components(separatedBy: directory.url.lastPathComponent + "/")[1]
                })
        }
        #expect(await found("invoices") == ["2026/Invoices", "2025/Invoices"])
        #expect(await found("invoices 26") == ["2026", "2026/Invoices", "2025/Invoices"])
        #expect(await finder.folders(matching: FolderQuery("a")).isEmpty)
    }
}
