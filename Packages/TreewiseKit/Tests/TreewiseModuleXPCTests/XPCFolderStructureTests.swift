#if os(macOS)
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseModuleInterface
    import TreewiseModuleXPC

    /// An add-on for folder structures over XPC (ADR 0091, ADR 0160): listed with its kind
    /// and asked for its licence only, as Treewise recognizes templates itself.
    @Suite struct XPCFolderStructureTests {
        private static let licensed = LicenceContext(
            keys: ["good"], trialStarts: [:], lastSeen: nil)

        @Test func listsItWithItsKind() async throws {
            let harness = Harness(modules: [], structures: [StubStructureModule(id: "t")])
            defer { withExtendedLifetime(harness) {} }
            let modules = try await harness.host().availableModules()
            #expect(modules.map(\.id) == ["t"])
            #expect(modules.map(\.kind) == [.folderStructure])
        }

        @Test func saysWhatItsLicenceLetsItDo() async throws {
            let harness = Harness(modules: [], structures: [StubStructureModule(id: "t")])
            defer { withExtendedLifetime(harness) {} }
            #expect(
                try await harness.host().licenceState(moduleID: "t", licence: .none) == .notTried)
        }

        @Test func isNotAskedForNames() async throws {
            let harness = Harness(modules: [], structures: [StubStructureModule(id: "t")])
            defer { withExtendedLifetime(harness) {} }
            await #expect(throws: NameModuleHostError.moduleFailed) {
                try await harness.host().derivedTemplates(
                    moduleID: "t", names: ["a"], folderName: "", licence: Self.licensed)
            }
        }

    }
#endif
