#if os(macOS)
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseModuleInterface
    import TreewiseModuleXPC

    /// The trip to the modules' process and back, over a real XPC connection inside
    /// the test process (ADR 0057).
    @Suite struct XPCModuleHostTests {
        private let request = NameRequest(
            id: "1", name: "a.pdf", contentType: "com.adobe.pdf", byteCount: 1, created: nil,
            modified: nil, siblingNames: ["b.pdf"], contentValues: ["text": .text("Invoice")])

        @Test func listsTheModules() async throws {
            let harness = Harness(modules: [StubModule(id: "m", neededContent: [.text])])
            defer { withExtendedLifetime(harness) {} }
            let modules = try await harness.host().availableModules()
            #expect(modules == [StubModule(id: "m", neededContent: [.text]).description])
        }

        @Test func saysWhichModulesReadTheYearBefore() async throws {
            let harness = Harness(modules: [StubModule(readingTheYearBefore: "m")])
            defer { withExtendedLifetime(harness) {} }
            let modules = try await harness.host().availableModules()
            #expect(modules.map(\.names.readsYearBefore) == [true])
        }

        @Test func carriesTheKeysToTheModuleAndItsLicenceStateBack() async throws {
            let harness = Harness(modules: [StubModule(id: "m", needsLicence: true)])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            #expect(
                try await host.licenceState(
                    moduleID: "m",
                    licence: LicenceContext(keys: ["bad", "good"], trialStarts: [:], lastSeen: nil))
                    == .licensed(licensee: "Ada"))
            #expect(
                try await host.licenceState(
                    moduleID: "m",
                    licence: LicenceContext(keys: [], trialStarts: ["m": Date()], lastSeen: nil))
                    == .unlicensed)
        }

        @Test func carriesTheLicenceWithTheNamesOfAFolder() async throws {
            var stub = StubModule(id: "m", derived: "{text}")
            stub.needsLicence = true
            let harness = Harness(modules: [stub])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            #expect(
                try await host.derivedTemplates(
                    moduleID: "m", names: ["a"], folderName: "", licence: .none
                ).isEmpty)
            #expect(
                try await host.derivedTemplates(
                    moduleID: "m", names: ["a"], folderName: "",
                    licence: LicenceContext(keys: ["good"], trialStarts: [:], lastSeen: nil))
                    == ["{text}"])
        }

        @Test func aModuleWithoutALicenceGivesNoState() async throws {
            let harness = Harness(modules: [StubModule(id: "m", needsLicence: false)])
            defer { withExtendedLifetime(harness) {} }
            #expect(
                try await harness.host().licenceState(moduleID: "m", licence: .none)
                    == nil)
        }

        @Test func carriesTheRequestToTheModuleAndTheProposalsBack() async throws {
            let harness = Harness(modules: [
                StubModule(id: "m") { [$0.contentValues] }
            ])
            defer { withExtendedLifetime(harness) {} }
            let proposals = try await harness.host().fieldValues(moduleID: "m", request: request)
            #expect(proposals == [["text": .text("Invoice")]])
        }

        /// A request carries the candidates the contents gave to the module (ADR 0169).
        @Test func carriesTheCandidatesInARequest() async throws {
            var asked = request
            asked.contentCandidates = ["sender": [ScoredValue(.text("Acme"), score: 0.7)]]
            let harness = Harness(modules: [
                StubModule(id: "m") {
                    [["sender": $0.contentCandidates["sender"]?.first?.value ?? .text("-")]]
                }
            ])
            defer { withExtendedLifetime(harness) {} }
            let proposals = try await harness.host().fieldValues(moduleID: "m", request: asked)
            #expect(proposals == [["sender": .text("Acme")]])
        }

        /// Contents travel in a step of their own, without a name (ADR 0059).
        @Test func carriesContentsToTheModuleAndWhatItFoundBack() async throws {
            let request = ContentRequest(
                id: "1", contentType: "com.adobe.pdf", byteCount: nil, created: nil,
                modified: nil, content: ModuleContent(text: "Invoice"))
            let harness = Harness(modules: [StubModule(id: "m")])
            defer { withExtendedLifetime(harness) {} }
            let values = try await harness.host().contentValues(moduleID: "m", request: request)
            #expect(values["text"] == .text("Invoice"))
        }

        /// The candidates come back with the values, at most as many per field as a host
        /// keeps (ADR 0169).
        @Test func carriesTheCandidatesTheContentsGaveBack() async throws {
            let request = ContentRequest(
                id: "1", contentType: "com.adobe.pdf", byteCount: nil, created: nil,
                modified: nil, content: ModuleContent(text: "Invoice"))
            let harness = Harness(modules: [StubModule(id: "m")])
            defer { withExtendedLifetime(harness) {} }
            let findings = try await harness.host().contentFindings(moduleID: "m", request: request)
            #expect(findings.values["text"] == .text("Invoice"))
            #expect(findings.candidates["text"]?.count == XPCModuleHost.maximumCandidates)
            #expect(findings.candidates["text"]?.first == ScoredValue(.text("Invoice"), score: 0.5))
        }

        /// The candidates reach the module with the names, by name (ADR 0169).
        @Test func carriesTheCandidatesToTheModule() async throws {
            let harness = Harness(modules: [StubModule(id: "m", derived: "{text}")])
            defer { withExtendedLifetime(harness) {} }
            let templates = try await harness.host().derivedTemplates(
                moduleID: "m",
                in: NamesInFolder(
                    names: ["a", "b"], folderName: "Tax",
                    candidates: [
                        "a": ["sender": [ScoredValue(.text("Acme"), score: 0.8)]],
                        "b": ["sender": [ScoredValue(.text("Bakker"), score: 0.4)]],
                    ]),
                licence: .none)
            #expect(templates == ["a=0.8 b=0.4"])
        }

        @Test func carriesALargeRequest() async throws {
            let large = ContentRequest(
                id: "1", contentType: "public.data", byteCount: nil, created: nil, modified: nil,
                content: ModuleContent(pageImages: [Data(count: 20_000_000)]))
            let harness = Harness(modules: [StubModule(id: "m")])
            defer { withExtendedLifetime(harness) {} }
            let values = try await harness.host().contentValues(moduleID: "m", request: large)
            #expect(values["size"] == .text("20000000"))
        }

        @Test func carriesADerivedTemplate() async throws {
            let harness = Harness(modules: [StubModule(id: "m", derived: "{text}")])
            defer { withExtendedLifetime(harness) {} }
            let template = try await harness.host().derivedTemplates(
                moduleID: "m", names: ["a"], folderName: "", licence: .none)
            #expect(template == ["{text}"])
        }

        @Test func carriesSeveralTemplatesTheBestFirst() async throws {
            var stub = StubModule(id: "m", derived: "{text}")
            stub.alternatives = ["Doc {text}", "Scan {seq}"]
            let harness = Harness(modules: [stub])
            defer { withExtendedLifetime(harness) {} }
            let templates = try await harness.host().derivedTemplates(
                moduleID: "m", names: ["a"], folderName: "", licence: .none)
            #expect(templates == ["{text}", "Doc {text}", "Scan {seq}"])
        }

        /// The folder's year and the names a year before reach the module (ADR 0090).
        @Test func carriesTheYearBeforeToTheModule() async throws {
            let harness = Harness(modules: [StubModule(id: "m", derived: "{text}")])
            defer { withExtendedLifetime(harness) {} }
            let templates = try await harness.host().derivedTemplates(
                moduleID: "m", names: ["a"], folderName: "Tax",
                years: FolderYears(year: 2026, namesYearBefore: ["x", "y"]), licence: .none)
            #expect(templates == ["2026 x y"])
        }

        /// What the contents of the files gave reaches the module, by name (ADR 0168).
        @Test func carriesWhatTheContentsGaveToTheModule() async throws {
            let harness = Harness(modules: [StubModule(id: "m", derived: "{text}")])
            defer { withExtendedLifetime(harness) {} }
            let templates = try await harness.host().derivedTemplates(
                moduleID: "m",
                in: NamesInFolder(
                    names: ["a", "b"], folderName: "Tax",
                    found: ["a": ["sender": .text("Acme")], "b": ["sender": .text("Bakker")]]),
                licence: .none)
            #expect(templates == ["a=Acme b=Bakker"])
        }

        @Test func carriesTheFolderNameToTheModule() async throws {
            let harness = Harness(modules: [StubModule(id: "m", derived: "{text}")])
            defer { withExtendedLifetime(harness) {} }
            let template = try await harness.host().derivedTemplates(
                moduleID: "m", names: ["a"], folderName: "Tax", licence: .none)
            #expect(template == ["Tax {text}"])
        }

        @Test func aModuleWithoutADerivedTemplateGivesNone() async throws {
            let harness = Harness(modules: [StubModule(id: "m")])
            defer { withExtendedLifetime(harness) {} }
            #expect(
                try await harness.host().derivedTemplates(
                    moduleID: "m", names: ["a"], folderName: "", licence: .none
                ).isEmpty)
        }

        @Test func anUnknownModuleFails() async {
            let harness = Harness(modules: [])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            await #expect(throws: NameModuleHostError.moduleFailed) {
                try await host.fieldValues(moduleID: "gone", request: request)
            }
        }

        @Test func aFailingModuleFails() async {
            let harness = Harness(modules: [StubModule(id: "m") { _ in throw StubError.failed }])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            await #expect(throws: NameModuleHostError.moduleFailed) {
                try await host.fieldValues(moduleID: "m", request: request)
            }
        }

        @Test func aModuleThatDoesNotAnswerTimesOut() async {
            let harness = Harness(modules: [StubModule(id: "m", answers: false)])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host(timeout: .milliseconds(20))
            await #expect(throws: NameModuleHostError.timedOut) {
                try await host.fieldValues(moduleID: "m", request: request)
            }
        }

        @Test func aStoppedProcessGivesUnavailable() async throws {
            let harness = Harness(modules: [StubModule(id: "m", answers: false)])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            let request = request
            let answer = Task { try await host.fieldValues(moduleID: "m", request: request) }
            await harness.waitForRequest()
            harness.dropConnections()
            await #expect(throws: NameModuleHostError.unavailable) { try await answer.value }
        }

        @Test func reconnectsAfterTheProcessStopped() async throws {
            let harness = Harness(modules: [StubModule(id: "m", neededContent: [])])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            _ = try await host.availableModules()
            harness.dropConnections()
            // The failure may or may not be seen first, depending on the timing.
            _ = try? await host.availableModules()
            #expect(try await host.availableModules().count == 1)
        }

        @Test func refusesAnAnswerThatIsTooLarge() async {
            let long = String(repeating: "a", count: XPCModuleHost.maximumResponseBytes + 1)
            let harness = Harness(modules: [
                StubModule(id: "m") { _ in [["text": .text(long)]]
                }
            ])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            await #expect(throws: NameModuleHostError.invalidResponse) {
                try await host.fieldValues(moduleID: "m", request: request)
            }
        }

        @Test func keepsOnlyTheFirstProposalsOfALongAnswer() async throws {
            let many = (0...XPCModuleHost.maximumValueSets).map {
                ["number": NameTemplate.Value.text("\($0)")]
            }
            let harness = Harness(modules: [StubModule(id: "m") { _ in many }])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            let proposals = try await host.fieldValues(moduleID: "m", request: request)
            #expect(proposals.count == XPCModuleHost.maximumValueSets)
        }

        @Test func cancellingEndsTheWait() async {
            let harness = Harness(modules: [StubModule(id: "m", answers: false)])
            defer { withExtendedLifetime(harness) {} }
            let host = harness.host()
            let request = request
            let task = Task { try await host.fieldValues(moduleID: "m", request: request) }
            await harness.waitForRequest()
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }
    }
#endif
