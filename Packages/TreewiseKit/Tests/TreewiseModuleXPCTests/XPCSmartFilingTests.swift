#if os(macOS)
    import Foundation
    import Testing
    import TreewiseModuleInterface
    import TreewiseModuleXPC

    /// The three questions to an add-on for filing over XPC (ADR 0189).
    @Suite struct XPCSmartFilingTests {
        /// Answers with what it was given, and nothing without a key.
        private struct EchoSmartFiling: SmartFilingModule {
            let description = AddOnDescription(
                id: "smartFiling",
                kind: .smartFiling(
                    SmartFilingCapabilities(
                        contentTypes: ["com.adobe.pdf"], neededContent: [.text], contentPages: 3,
                        version: 2)))

            func record(for request: ContentRequest) async throws -> SmartFilingRecord? {
                guard !request.licence.keys.isEmpty else { return nil }
                return SmartFilingRecord(data: Data((request.content.text ?? "").utf8))
            }

            func learn(_ lesson: SmartFilingLesson) async throws -> SmartFilingLearned? {
                let names = lesson.added.map(\.name).joined(separator: ",")
                return SmartFilingLearned(
                    memory: SmartFilingMemory(
                        data: (lesson.memory?.data ?? Data()) + Data(names.utf8)),
                    report: lesson.isLast
                        ? SmartFilingReport(folders: [], mixups: [], copies: []) : nil)
            }

            func advice(on question: SmartFilingQuestion) async throws -> SmartFilingAdvice? {
                SmartFilingAdvice(
                    sureness: .ofOneOfThree,
                    places: question.learned.map {
                        SmartFilingPlace(
                            id: $0.id, folders: ["{year}"], year: 2026, share: 1,
                            documents: $0.memory.data.count, documentsOfSender: 0)
                    }, sender: question.name)
            }
        }

        private static let licensed = LicenceContext(
            keys: ["good"], trialStarts: [:], lastSeen: nil)

        private func request(_ licence: LicenceContext) -> ContentRequest {
            var request = ContentRequest(
                id: "1", contentType: "com.adobe.pdf", byteCount: 1, created: nil, modified: nil,
                content: ModuleContent(text: "Hello"))
            request.licence = licence
            return request
        }

        private func withHost(_ body: (XPCModuleHost) async throws -> Void) async throws {
            let harness = Harness(modules: [StubModule(id: "m")], smartFiling: [EchoSmartFiling()])
            defer { withExtendedLifetime(harness) {} }
            try await body(harness.host())
        }

        @Test func listsItWithWhatItNeeds() async throws {
            try await withHost { host in
                let modules = try await host.availableModules()
                #expect(modules.compactMap(\.smartFiling?.version) == [2])
            }
        }

        @Test func bringsARecordBackAndNoneWithoutALicence() async throws {
            try await withHost { host in
                let record = try await host.smartFilingRecord(
                    moduleID: "smartFiling", request: request(Self.licensed))
                #expect(record?.data == Data("Hello".utf8))
                #expect(
                    try await host.smartFilingRecord(
                        moduleID: "smartFiling", request: request(.none)) == nil)
            }
        }

        @Test func learnsFurtherFromWhatItLearnedBefore() async throws {
            try await withHost { host in
                let document = FiledDocument(number: 1, name: "Deed", folders: [], record: nil)
                let first = try await host.smartFilingLearned(
                    moduleID: "smartFiling",
                    lesson: SmartFilingLesson(
                        memory: nil, folderName: "House", added: [document], isLast: false,
                        licence: Self.licensed))
                #expect(first?.report == nil)
                let second = try await host.smartFilingLearned(
                    moduleID: "smartFiling",
                    lesson: SmartFilingLesson(
                        memory: first?.memory, folderName: "House", added: [document],
                        licence: Self.licensed))
                #expect(second?.memory.data == Data("DeedDeed".utf8))
                #expect(second?.report != nil)
            }
        }

        /// A folder of a few thousand documents is more than any other answer may hold.
        @Test func bringsTheMemoryOfALargeFolderBack() async throws {
            try await withHost { host in
                let large = Data(count: XPCModuleHost.maximumResponseBytes + 1)
                let learned = try await host.smartFilingLearned(
                    moduleID: "smartFiling",
                    lesson: SmartFilingLesson(
                        memory: SmartFilingMemory(data: large), folderName: "House", added: [],
                        licence: Self.licensed))
                #expect(learned?.memory.data.count == large.count)
            }
        }

        @Test func bringsAdviceBack() async throws {
            try await withHost { host in
                let question = SmartFilingQuestion(
                    name: "Paper", record: SmartFilingRecord(data: Data()),
                    learned: [
                        .init(
                            id: "a", folderName: "A", memory: SmartFilingMemory(data: Data([1, 2])))
                    ],
                    licence: Self.licensed)
                let advice = try await host.smartFilingAdvice(
                    moduleID: "smartFiling", question: question)
                #expect(advice?.sureness == .ofOneOfThree)
                #expect(advice?.places.first?.id == "a")
                #expect(advice?.places.first?.documents == 2)
                #expect(advice?.sender == "Paper")
            }
        }

        @Test func aModuleForNamesIsNotAskedToFile() async throws {
            try await withHost { host in
                await #expect(throws: NameModuleHostError.moduleFailed) {
                    try await host.smartFilingRecord(moduleID: "m", request: request(Self.licensed))
                }
            }
        }
    }
#endif
