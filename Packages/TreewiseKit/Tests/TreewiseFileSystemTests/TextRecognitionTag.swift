import Foundation
import Testing

extension Tag {
    /// Tests that recognize text with Vision (ADR 0163, ADR 0164).
    @Tag static var textRecognition: Tag
}

extension Trait where Self == ConditionTrait {
    /// Runs a test only where Vision can recognize text: not on the GitHub runner, where it
    /// waits for a model it never loads (ADR 0164). On a Mac it runs in every local gate.
    static var needsTextRecognition: Self {
        .enabled(
            if: ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == nil,
            "Vision does not load its model on the GitHub runner (ADR 0164)")
    }
}
