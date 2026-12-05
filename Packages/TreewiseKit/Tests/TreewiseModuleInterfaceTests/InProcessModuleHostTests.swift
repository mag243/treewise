import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

/// The host that runs the free modules inside the app, as the iPad does (ADR 0129).
@Suite struct InProcessModuleHostTests {
    /// A name module that answers with what it was given, to see the host pass it on.
    private struct EchoModule: NameModule {
        let description = AddOnDescription(
            id: "echo", contentTypes: ["public.data"], neededContent: [], fields: [],
            defaultTemplate: "{text}", isFree: true)

        func fieldValues(for request: NameRequest) async throws -> [[String: NameTemplate.Value]] {
            [["text": .text(request.name)]]
        }

        func derivedTemplates(
            fromNames names: [String], folderName: String, years: FolderYears?,
            licence: LicenceContext
        ) -> [String] {
            (1...9).map { "{text} \(folderName) \($0)" }
        }
    }

    /// An add-on of the other kind, for folder structures.
    private struct StructureModule: FolderStructureModule {
        let description = AddOnDescription(id: "structure", kind: .folderStructure)
    }

    private let host = InProcessModuleHost(modules: [EchoModule(), StructureModule()])

    private func request(_ name: String) -> NameRequest {
        NameRequest(
            id: "1", name: name, contentType: "public.data", byteCount: 1, created: nil,
            modified: nil, siblingNames: [])
    }

    @Test func listsTheModulesItRuns() async throws {
        #expect(try await host.availableModules().map(\.id) == ["echo", "structure"])
    }

    @Test func passesARequestToItsModule() async throws {
        let values = try await host.fieldValues(moduleID: "echo", request: request("Beach.jpg"))

        #expect(values == [["text": .text("Beach.jpg")]])
    }

    @Test func givesAtMostAsManyTemplatesAsTheMacsService() async throws {
        let templates = try await host.derivedTemplates(
            moduleID: "echo", names: ["a", "b", "c"], folderName: "Trip", licence: .none)

        #expect(templates.count == AddOnLimits.maximumTemplates)
        #expect(templates.first == "{text} Trip 1")
    }

    /// A module that reads no contents recognizes from the names, whatever the contents gave
    /// (ADR 0168).
    @Test func givesAModuleThatReadsNoContentsTheNamesAlone() async throws {
        let templates = try await host.derivedTemplates(
            moduleID: "echo",
            in: NamesInFolder(
                names: ["a"], folderName: "Trip", found: ["a": ["sender": .text("Acme")]]),
            licence: .none)

        #expect(templates.first == "{text} Trip 1")
    }

    @Test func refusesAModuleItDoesNotRun() async {
        await #expect(throws: NameModuleHostError.moduleFailed) {
            try await host.fieldValues(moduleID: "advanced", request: request("Beach.jpg"))
        }
    }

    @Test func asksAnAddOnForFolderStructuresNoNames() async {
        await #expect(throws: NameModuleHostError.moduleFailed) {
            try await host.derivedTemplates(
                moduleID: "structure", names: ["a"], folderName: "", licence: .none)
        }
    }
}
