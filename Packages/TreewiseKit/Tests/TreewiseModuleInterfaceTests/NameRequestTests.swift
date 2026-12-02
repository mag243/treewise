import Foundation
import Testing
import TreewiseModuleInterface

/// A request must survive the trip to the module's process (ADR 0057).
@Suite struct NameRequestTests {
    @Test func aRequestSurvivesEncoding() throws {
        let request = NameRequest(
            id: "1", name: "scan.pdf", contentType: "com.adobe.pdf", byteCount: 12,
            created: Date(timeIntervalSince1970: 1), modified: nil, siblingNames: ["a.pdf"],
            contentValues: ["sender": .text("Kleine Bakker")])
        let decoded = try JSONDecoder().decode(
            NameRequest.self, from: JSONEncoder().encode(request))
        #expect(decoded == request)
    }

    @Test func aContentRequestSurvivesEncoding() throws {
        var request = ContentRequest(
            id: "1", contentType: "com.adobe.pdf", byteCount: 12,
            created: Date(timeIntervalSince1970: 1), modified: nil,
            content: ModuleContent(
                text: "Invoice",
                positionedText: [
                    PositionedText(
                        text: "Invoice", page: 0, x: 0.1, y: 0.2, width: 0.3, height: 0.4)
                ],
                pageImages: [Data([1, 2])], isRecognized: true))
        request.licence = LicenceContext(keys: ["k"], trialStarts: [:], lastSeen: nil)
        let decoded = try JSONDecoder().decode(
            ContentRequest.self, from: JSONEncoder().encode(request))
        #expect(decoded == request)
    }

    /// Content written before it said whether its text was recognized holds read text.
    @Test func contentWithoutSayingSoHoldsReadText() throws {
        let decoded = try JSONDecoder().decode(
            ModuleContent.self, from: Data(#"{"text":"Invoice"}"#.utf8))
        #expect(decoded == ModuleContent(text: "Invoice"))
    }

    @Test func contentHoldsNothingUnlessGiven() {
        let content = ModuleContent()
        #expect(content.text == nil)
        #expect(content.positionedText == nil)
        #expect(content.pageImages == nil)
    }
}
