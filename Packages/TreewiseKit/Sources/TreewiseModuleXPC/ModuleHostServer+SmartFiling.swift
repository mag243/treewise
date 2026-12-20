#if os(macOS)
    import Foundation
    import TreewiseModuleInterface

    /// Running an add-on for filing in the service (ADR 0189).
    extension ModuleHostServer {
        /// Runs a module on a file's contents and replies with its record.
        public func smartFilingRecord(
            moduleID: String, request: Data, reply: @escaping @Sendable (Data?) -> Void
        ) {
            answer(moduleID, to: request, as: ContentRequest.self, reply: reply) {
                try await $0.record(for: $1)
            }
        }

        /// Runs a module on a lesson and replies with what it learned.
        public func smartFilingLearned(
            moduleID: String, lesson: Data, reply: @escaping @Sendable (Data?) -> Void
        ) {
            answer(moduleID, to: lesson, as: SmartFilingLesson.self, reply: reply) {
                try await $0.learn($1)
            }
        }

        /// Runs a module on a question and replies with its advice.
        public func smartFilingAdvice(
            moduleID: String, question: Data, reply: @escaping @Sendable (Data?) -> Void
        ) {
            answer(moduleID, to: question, as: SmartFilingQuestion.self, reply: reply) {
                try await $0.advice(on: $1)
            }
        }

        /// Runs `work` on the add-on for filing with this id and what was asked, and replies
        /// with a list of its answer, or an empty one when it gave none.
        private func answer<Asked: Decodable & Sendable, Answer: Encodable & Sendable>(
            _ moduleID: String, to asked: Data, as type: Asked.Type,
            reply: @escaping @Sendable (Data?) -> Void,
            work: @escaping @Sendable (any SmartFilingModule, Asked) async throws -> Answer?
        ) {
            guard
                let module = modules.first(where: { $0.id == moduleID }) as? any SmartFilingModule,
                let decoded = try? ModuleWire.decode(type, from: asked)
            else {
                reply(nil)
                return
            }
            run(moduleID, reply: reply) { [try await work(module, decoded)].compactMap(\.self) }
        }
    }
#endif
