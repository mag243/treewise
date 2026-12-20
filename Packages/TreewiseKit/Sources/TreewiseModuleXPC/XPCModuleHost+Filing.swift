#if os(macOS)
    import Foundation
    import TreewiseModuleInterface

    /// Asking an add-on for filing over XPC (ADR 0189).
    extension XPCModuleHost {
        /// Asks what a file's contents say.
        public func filingRecord(moduleID: String, request: ContentRequest) async throws
            -> FilingRecord?
        {
            let encoded = try ModuleWire.encode(request)
            let data = try await ask { service, reply in
                service.filingRecord(moduleID: moduleID, request: encoded, reply: reply)
            }
            return try decode([FilingRecord].self, from: data).first
        }

        /// Asks to learn from the documents of a folder.
        public func filingLearned(moduleID: String, lesson: FilingLesson) async throws
            -> FilingLearned?
        {
            let encoded = try ModuleWire.encode(lesson)
            let data = try await ask { service, reply in
                service.filingLearned(moduleID: moduleID, lesson: encoded, reply: reply)
            }
            return try decode(
                [FilingLearned].self, from: data, atMost: Self.maximumMemoryBytes
            ).first
        }

        /// Asks where a document belongs.
        public func filingAdvice(moduleID: String, question: FilingQuestion) async throws
            -> FilingAdvice?
        {
            let encoded = try ModuleWire.encode(question)
            let data = try await ask { service, reply in
                service.filingAdvice(moduleID: moduleID, question: encoded, reply: reply)
            }
            return try decode([FilingAdvice].self, from: data).first?.limited
        }
    }
#endif
