#if os(macOS)
    import Foundation
    import TreewiseModuleInterface

    /// Asking an add-on for filing over XPC (ADR 0189).
    extension XPCModuleHost {
        /// Asks what a file's contents say.
        public func smartFilingRecord(moduleID: String, request: ContentRequest) async throws
            -> SmartFilingRecord?
        {
            let encoded = try ModuleWire.encode(request)
            let data = try await ask { service, reply in
                service.smartFilingRecord(moduleID: moduleID, request: encoded, reply: reply)
            }
            return try decode([SmartFilingRecord].self, from: data).first
        }

        /// Asks to learn from the documents of a folder.
        public func smartFilingLearned(moduleID: String, lesson: SmartFilingLesson) async throws
            -> SmartFilingLearned?
        {
            let encoded = try ModuleWire.encode(lesson)
            let data = try await ask { service, reply in
                service.smartFilingLearned(moduleID: moduleID, lesson: encoded, reply: reply)
            }
            return try decode(
                [SmartFilingLearned].self, from: data, atMost: AddOnLimits.maximumMemoryBytes
            ).first
        }

        /// Asks where a document belongs.
        public func smartFilingAdvice(moduleID: String, question: SmartFilingQuestion) async throws
            -> SmartFilingAdvice?
        {
            let encoded = try ModuleWire.encode(question)
            let data = try await ask { service, reply in
                service.smartFilingAdvice(moduleID: moduleID, question: encoded, reply: reply)
            }
            return try decode([SmartFilingAdvice].self, from: data).first?.limited
        }
    }
#endif
