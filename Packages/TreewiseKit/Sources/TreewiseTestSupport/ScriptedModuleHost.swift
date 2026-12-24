import Foundation
import Synchronization
import TreewiseCore
import TreewiseModuleInterface

/// A module host that answers from a script, for tests of what uses modules.
public final class ScriptedModuleHost: AddOnHosting {
    private let modules: [AddOnDescription]
    private let answers: [String: Result<[[String: NameTemplate.Value]], NameModuleHostError>]
    private let received = Mutex<[NameRequest]>([])
    private let contentReceived = Mutex<[(moduleID: String, request: ContentRequest)]>([])
    private let contentAnswers = Mutex<[String: [String: NameTemplate.Value]]>([:])
    private let logoAnswers = Mutex<[String: [String: NameTemplate.Value]]>([:])
    private let echoing = Mutex<Set<String>>([])
    private let templates = Mutex<[String: [String]]>([:])
    private let licences = Mutex<[String: ModuleLicenceState]>([:])
    private let askedKeys = Mutex<[[String]]>([])
    private let failingLicences = Mutex<Set<String>>([])
    private let modulesFail = Mutex(false)
    private let askedNames = Mutex<[[String]]>([])
    private let askedYears = Mutex<[(moduleID: String, years: FolderYears?)]>([])
    private let askedFound = Mutex<
        [(moduleID: String, found: [String: [String: NameTemplate.Value]])]
    >(
        [])
    private let templatesWithContents = Mutex<[String: [String]]>([:])
    private let templatesByNames = Mutex<[String: [Set<String>: [String]]]>([:])
    private let templatesByNamesWithContents = Mutex<[String: [Set<String>: [String]]]>([:])
    private let contentCandidates = Mutex<[String: [String: [ScoredValue]]]>([:])
    private let askedCandidates = Mutex<
        [(moduleID: String, candidates: [String: [String: [ScoredValue]]])]
    >([])
    private let gate = Mutex(Gate())
    /// What it answers as an add-on for filing (ADR 0189).
    public let smartFiling = ScriptedSmartFiling()

    /// The requests being answered, and those held back until enough are open.
    private struct Gate {
        var threshold: Int?
        var total = 0
        var started: [(moduleID: String, id: String)] = []
        var open: [String: Int] = [:]
        var mostOpen: [String: Int] = [:]
        var held: [CheckedContinuation<Void, Never>] = []
    }

    /// Creates a host with modules and each module's answer. A module without an
    /// answer fails with `moduleFailed`.
    public init(
        modules: [AddOnDescription],
        answers: [String: Result<[[String: NameTemplate.Value]], NameModuleHostError>]
    ) {
        self.modules = modules
        self.answers = answers
    }

    /// The requests received so far.
    public var requests: [NameRequest] { received.withLock { $0 } }

    /// The templates modules derive, by module id: the first of each module's.
    public var derivedTemplates: [String: String] {
        templates.withLock { $0.compactMapValues(\.first) }
    }
    /// Scripts the template a module derives.
    public func setDerivedTemplate(_ template: String, for moduleID: String) {
        templates.withLock { $0[moduleID] = [template] }
    }
    /// Scripts the templates a module derives, the best first.
    public func setDerivedTemplates(_ list: [String], for moduleID: String) {
        templates.withLock { $0[moduleID] = list }
    }

    /// The names each question for templates carried, in order.
    public var namesAskedAbout: [[String]] { askedNames.withLock { $0 } }
    /// The years each question for templates carried, by module id, in order.
    public var yearsAskedAbout: [(moduleID: String, years: FolderYears?)] {
        askedYears.withLock { $0 }
    }

    /// What the contents gave, by name, in each question for templates, by module id, in
    /// order (ADR 0168).
    public var foundAskedAbout: [(moduleID: String, found: [String: [String: NameTemplate.Value]])]
    {
        askedFound.withLock { $0 }
    }
    /// Scripts the templates a module derives once it is given what contents gave, the best
    /// first (ADR 0168).
    public func setDerivedTemplatesWithContents(_ list: [String], for moduleID: String) {
        templatesWithContents.withLock { $0[moduleID] = list }
    }

    /// Scripts the templates a module derives when asked about exactly `names`, the best
    /// first, whatever else is scripted for it; `withContents` once it is given what
    /// contents gave.
    public func setDerivedTemplates(
        _ list: [String], for moduleID: String, askedAbout names: [String],
        withContents: [String]? = nil
    ) {
        templatesByNames.withLock { $0[moduleID, default: [:]][Set(names)] = list }
        templatesByNamesWithContents.withLock {
            $0[moduleID, default: [:]][Set(names)] = withContents
        }
    }

    /// The scripted templates, if any.
    public func derivedTemplates(
        moduleID: String, in folder: NamesInFolder, licence: LicenceContext
    ) async throws -> [String] {
        let (names, years, found) = (folder.names, folder.years, folder.found)
        askedNames.withLock { $0.append(names) }
        askedYears.withLock { $0.append((moduleID, years)) }
        askedFound.withLock { $0.append((moduleID, found)) }
        askedCandidates.withLock { $0.append((moduleID, folder.candidates)) }
        if !found.isEmpty,
            let list = templatesByNamesWithContents.withLock({ $0[moduleID]?[Set(names)] })
        {
            return list
        }
        if let list = templatesByNames.withLock({ $0[moduleID]?[Set(names)] }) { return list }
        if !found.isEmpty, let list = templatesWithContents.withLock({ $0[moduleID] }) {
            return list
        }
        return templates.withLock { $0[moduleID] ?? [] }
    }

    /// The keys each licence question carried, in order.
    public var licenceKeys: [[String]] { askedKeys.withLock { $0 } }
    /// Scripts a module's licence state; a module without one needs no licence.
    public func setLicenceState(_ state: ModuleLicenceState, for moduleID: String) {
        licences.withLock { $0[moduleID] = state }
    }

    /// Makes the licence question about a module fail, as when its process cannot be reached.
    public func failLicenceChecks(of moduleID: String) {
        _ = failingLicences.withLock { $0.insert(moduleID) }
    }

    /// Records the keys and gives the scripted licence state, if any.
    public func licenceState(moduleID: String, licence: LicenceContext)
        async throws -> ModuleLicenceState?
    {
        askedKeys.withLock { $0.append(licence.keys) }
        if failingLicences.withLock({ $0.contains(moduleID) }) {
            throw NameModuleHostError.unavailable
        }
        return licences.withLock { $0[moduleID] }
    }

    /// The scripted modules.
    public func availableModules() async throws -> [AddOnDescription] {
        if modulesFail.withLock({ $0 }) { throw NameModuleHostError.unavailable }
        return modules
    }

    /// Makes asking which add-ons there are fail, as when their process cannot be reached.
    public func failAvailableModules() {
        modulesFail.withLock { $0 = true }
    }

    /// Makes asking which add-ons there are work again, as when their process is back.
    public func reachAvailableModules() {
        modulesFail.withLock { $0 = false }
    }

    /// How long answers are held at most. A caller that keeps enough requests open never
    /// meets it; one that asks one at a time then gets its answers, and fails its test
    /// on the count instead of hanging. Far longer than a busy runner takes to get round to
    /// the caller, tens of seconds while every suite runs at once.
    public static let longestHold = Duration.seconds(300)

    /// Holds each answer back until `count` requests are open at once, or until all
    /// `total` requests have arrived; so a test sees how many the caller keeps open.
    public func holdAnswers(untilOpen count: Int, total: Int) {
        gate.withLock {
            $0.threshold = count
            $0.total = total
        }
        Task {
            try? await Task.sleep(for: Self.longestHold)
            releaseAll()
        }
    }

    /// Holds every answer back until `releaseAnswers()`, however many requests are open.
    public func holdAllAnswers() {
        gate.withLock {
            $0.threshold = .max
            $0.total = .max
        }
    }

    /// Lets every held answer go, and answers later requests at once.
    public func releaseAnswers() {
        releaseAll()
    }

    private func releaseAll() {
        let held = gate.withLock { gate -> [CheckedContinuation<Void, Never>] in
            gate.threshold = nil
            defer { gate.held = [] }
            return gate.held
        }
        for continuation in held { continuation.resume() }
    }

    /// The most requests that were open at once, by module id.
    public var mostOpenAtOnce: [String: Int] { gate.withLock { $0.mostOpen } }
    /// The ids of the items a module was asked about, in the order the requests arrived.
    public func askedOrder(of moduleID: String) -> [String] {
        gate.withLock { $0.started.filter { $0.moduleID == moduleID }.map(\.id) }
    }

    /// The content requests received so far, by module id, in order.
    public var contentRequests: [(moduleID: String, request: ContentRequest)] {
        contentReceived.withLock { $0 }
    }

    /// Scripts the values a module finds in contents; a module without them finds none.
    public func setContentValues(_ values: [String: NameTemplate.Value], for moduleID: String) {
        contentAnswers.withLock { $0[moduleID] = values }
    }

    /// Scripts the values a module finds once it gets a logo's text too (ADR 0163); without
    /// them it finds what `setContentValues` says either way.
    public func setLogoContentValues(_ values: [String: NameTemplate.Value], for moduleID: String) {
        logoAnswers.withLock { $0[moduleID] = values }
    }

    /// Scripts the candidates a module gives beside its values (ADR 0169).
    public func setContentCandidates(_ candidates: [String: [ScoredValue]], for moduleID: String) {
        contentCandidates.withLock { $0[moduleID] = candidates }
    }

    /// The candidates each recognizing carried, by name, in order (ADR 0169).
    public var candidatesAskedAbout:
        [(moduleID: String, candidates: [String: [String: [ScoredValue]]])]
    {
        askedCandidates.withLock { $0 }
    }

    /// Records the content request and gives the scripted values and candidates.
    public func contentFindings(moduleID: String, request: ContentRequest) async throws
        -> ContentFindings
    {
        contentReceived.withLock { $0.append((moduleID, request)) }
        guard answers[moduleID] != nil else { throw NameModuleHostError.moduleFailed }
        let candidates = contentCandidates.withLock { $0[moduleID] ?? [:] }
        if request.content.pictureText != nil, let logo = logoAnswers.withLock({ $0[moduleID] }) {
            return ContentFindings(values: logo, candidates: candidates)
        }
        return ContentFindings(
            values: contentAnswers.withLock { $0[moduleID] ?? [:] }, candidates: candidates)
    }

    /// Has a module answer with what was found in the file's contents, as Advanced File
    /// Name Patterns does, rather than with its scripted answer.
    public func echoContentValues(of moduleID: String) {
        echoing.withLock { _ = $0.insert(moduleID) }
    }

    /// Records the request and gives the scripted answer, held back while asked to.
    public func fieldValues(moduleID: String, request: NameRequest) async throws
        -> [[String: NameTemplate.Value]]
    {
        received.withLock { $0.append(request) }
        await arrive(moduleID: moduleID, id: request.id)
        gate.withLock { $0.open[moduleID, default: 0] -= 1 }
        let scripted = try (answers[moduleID] ?? .failure(.moduleFailed)).get()
        return echoing.withLock { $0.contains(moduleID) } ? [request.contentValues] : scripted
    }

    private func arrive(moduleID: String, id: String) async {
        await withCheckedContinuation { continuation in
            let released = gate.withLock { gate -> [CheckedContinuation<Void, Never>] in
                gate.started.append((moduleID, id))
                gate.open[moduleID, default: 0] += 1
                gate.mostOpen[moduleID] = max(
                    gate.mostOpen[moduleID] ?? 0, gate.open[moduleID] ?? 0)
                let openNow = gate.open.values.reduce(0, +)
                guard let threshold = gate.threshold, openNow < threshold,
                    gate.started.count < gate.total
                else {
                    defer { gate.held = [] }
                    return gate.held + [continuation]
                }
                gate.held.append(continuation)
                return []
            }
            for waiting in released { waiting.resume() }
        }
    }
}
