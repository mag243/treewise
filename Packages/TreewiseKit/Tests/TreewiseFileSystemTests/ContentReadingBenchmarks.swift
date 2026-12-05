import Foundation
import Testing
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

extension Tag {
    /// Measurements of how long reading takes (ADR 0073).
    @Tag static var benchmark: Tag
}

/// What reading several documents at once gains over one at a time: the texts of PDFs of
/// three pages, and the text in the logos of letters (ADR 0073, amended 2026-12-05). Made-up
/// documents in a `TempDirectory`. Runs only with TREEWISE_BENCHMARK=1
/// (`tools/build.sh benchmark`); each measurement is an attachment, with no target, as the
/// gain depends on the Mac.
@Suite(
    .tags(.benchmark),
    .enabled(
        if: ProcessInfo.processInfo.environment["TREEWISE_BENCHMARK"] == "1",
        "set TREEWISE_BENCHMARK=1 (tools/build.sh benchmark)"))
struct ContentReadingBenchmarks {
    /// The PDFs whose texts are read.
    private static let textDocuments = 60
    /// The letters whose logos are read: fewer, as each takes longer.
    private static let logoDocuments = 16
    /// The pages of each PDF, as Advanced File Name Patterns reads them.
    private static let pages = 3
    /// The lines of text on each page.
    private static let linesPerPage = 10
    /// How often each measurement runs; the median counts.
    private static let runs = 3

    private let folder: TempDirectory
    private let extractor = ContentExtractor()

    init() throws {
        folder = try TempDirectory()
    }

    @Test func readingTextsAtOnce() async throws {
        let urls = try (0..<Self.textDocuments).map { index in
            let url = folder.url("invoice \(index).pdf")
            let pages = (0..<Self.pages).map { page in
                (0..<Self.linesPerPage).map { "Invoice \(index) page \(page) line \($0) Acme" }
            }
            try ContentFixtures.writePDF(pages: pages, to: url)
            return url
        }
        try await compare(
            "texts of \(Self.textDocuments) PDFs of \(Self.pages) pages", urls, kinds: [.text])
    }

    @Test(.needsTextRecognition) func readingLogosAtOnce() async throws {
        let urls = try (0..<Self.logoDocuments).map { index in
            let url = folder.url("letter \(index).pdf")
            try ContentFixtures.writeLetterheadPDF(
                logo: ["KLEINE BAKKER \(index)"], text: ["Dear customer,", "Your order"],
                to: url)
            return url
        }
        // The model loads once, before either is timed (ADR 0163).
        _ = extractor.warmRecognition()
        try await compare("logos of \(Self.logoDocuments) letters", urls, kinds: [.pictureText])
    }

    /// Times reading `urls` one at a time and `documentsAtOnce` at a time, and records both
    /// and the gain.
    private func compare(_ what: String, _ urls: [URL], kinds: Set<ModuleContentKind>)
        async throws
    {
        let serial = await median { await read(urls, kinds: kinds, atOnce: 1) }
        let atOnce = ContentExtractor.documentsAtOnce
        let parallel = await median { await read(urls, kinds: kinds, atOnce: atOnce) }
        let gain = serial / parallel
        let line =
            "Reading the \(what): one at a time \(Self.text(serial)), \(atOnce) at a time "
            + "\(Self.text(parallel)), \(gain.formatted(.number.precision(.fractionLength(1))))× "
            + "as fast (median of \(Self.runs), \(ProcessInfo.processInfo.activeProcessorCount) cores)"
        Attachment.record(line, named: "Reading the \(what).txt")
    }

    /// Reads every document, at most `atOnce` at the same time, away from the main actor.
    private func read(_ urls: [URL], kinds: Set<ModuleContentKind>, atOnce: Int) async {
        let extractor = extractor
        await withTaskGroup(of: Void.self) { group in
            var next = urls.makeIterator()
            func addNext() {
                guard let url = next.next() else { return }
                group.addTask { _ = extractor.content(of: url, kinds: kinds, pages: Self.pages) }
            }
            for _ in 0..<atOnce { addNext() }
            while await group.next() != nil { addNext() }
        }
    }

    private func median(_ body: () async -> Void) async -> Duration {
        var durations: [Duration] = []
        for _ in 0..<Self.runs {
            let start = ContinuousClock.now
            await body()
            durations.append(ContinuousClock.now - start)
        }
        return durations.sorted()[Self.runs / 2]
    }

    private static func text(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 0)))
    }
}
