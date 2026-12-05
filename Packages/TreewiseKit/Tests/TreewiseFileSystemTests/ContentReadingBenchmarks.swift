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
        await curve(urls, kinds: [.text])
    }

    /// How the time and the cores busy go with how many are read at once, to see where
    /// more stops paying.
    private func curve(_ urls: [URL], kinds: Set<ModuleContentKind>) async {
        let levels = Set(Self.levels + [ContentExtractor.documentsAtOnce]).sorted()
        var parts: [String] = []
        for level in levels {
            let run = await median { await read(urls, kinds: kinds, atOnce: level) }
            parts.append("\(level) at a time \(Self.text(run.wall)) using \(Self.cores(run)) cores")
        }
        Attachment.record(
            "Reading the texts at once: " + parts.joined(separator: "; "),
            named: "Reading the texts at once.txt")
    }

    /// How many at once the curve tries, besides the Mac's own limit.
    private static let levels = [1, 2, 4, 6, 8]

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

    /// Times reading `urls` one at a time and `documentsAtOnce` at a time, and records both,
    /// the gain, and how many cores were busy on average: the processor time the process
    /// used over the time that passed.
    private func compare(_ what: String, _ urls: [URL], kinds: Set<ModuleContentKind>)
        async throws
    {
        let serial = await median { await read(urls, kinds: kinds, atOnce: 1) }
        let atOnce = ContentExtractor.documentsAtOnce
        let parallel = await median { await read(urls, kinds: kinds, atOnce: atOnce) }
        let gain = serial.wall / parallel.wall
        let line =
            "Reading the \(what): one at a time \(Self.text(serial.wall)) using "
            + "\(Self.cores(serial)) cores, \(atOnce) at a time \(Self.text(parallel.wall)) using "
            + "\(Self.cores(parallel)) cores, \(gain.formatted(.number.precision(.fractionLength(1))))× "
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

    /// The run of median duration: the time that passed and the processor time used.
    private func median(_ body: () async -> Void) async -> (wall: Duration, processor: Duration) {
        var measured: [(wall: Duration, processor: Duration)] = []
        for _ in 0..<Self.runs {
            let (start, used) = (ContinuousClock.now, Self.processorTime())
            await body()
            measured.append((ContinuousClock.now - start, Self.processorTime() - used))
        }
        return measured.sorted { $0.wall < $1.wall }[Self.runs / 2]
    }

    /// The processor time this process has used, over all its threads.
    private static func processorTime() -> Duration {
        var time = timespec()
        clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time)
        return .seconds(time.tv_sec) + .nanoseconds(time.tv_nsec)
    }

    /// How many cores were busy on average during `run`.
    private static func cores(_ run: (wall: Duration, processor: Duration)) -> String {
        (run.processor / run.wall).formatted(.number.precision(.fractionLength(1)))
    }

    private static func text(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 0)))
    }
}
