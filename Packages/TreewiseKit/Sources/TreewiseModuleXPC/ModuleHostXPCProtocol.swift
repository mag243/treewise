#if os(macOS)
    import Foundation
    import TreewiseCore
    import TreewiseModuleInterface

    /// What the app asks the modules' service over XPC (ADR 0057). Everything travels
    /// as `ModuleWire` data: the service gets no object that leads back to the app.
    @objc public protocol ModuleHostXPCProtocol {
        /// Replies with the encoded module descriptions.
        func listModules(reply: @escaping @Sendable (Data?) -> Void)
        /// Replies with the encoded sets of values, or nil when the module failed or is not known.
        func fieldValues(
            moduleID: String, request: Data, reply: @escaping @Sendable (Data?) -> Void)
        /// Replies with the encoded findings a file's contents give, or nil when the module
        /// failed or is not known (ADR 0059, ADR 0169).
        func contentFindings(
            moduleID: String, request: Data, reply: @escaping @Sendable (Data?) -> Void)
        /// Replies with an encoded list of templates, the best first, or nil when the module
        /// is not known.
        func derivedTemplate(
            moduleID: String, names: Data, reply: @escaping @Sendable (Data?) -> Void)
        /// Replies with an encoded list of at most one licence state, or nil when the
        /// module is not known.
        func licenceState(
            moduleID: String, question: Data, reply: @escaping @Sendable (Data?) -> Void)

        /// Replies with an encoded list of at most one record of a file's contents, or nil
        /// when the module failed or is not known (ADR 0189).
        func smartFilingRecord(
            moduleID: String, request: Data, reply: @escaping @Sendable (Data?) -> Void)

        /// Replies with an encoded list of at most one answer to a lesson, or nil when the
        /// module failed or is not known (ADR 0189).
        func smartFilingLearned(
            moduleID: String, lesson: Data, reply: @escaping @Sendable (Data?) -> Void)

        /// Replies with an encoded list of at most one advice, or nil when the module failed
        /// or is not known (ADR 0189).
        func smartFilingAdvice(
            moduleID: String, question: Data, reply: @escaping @Sendable (Data?) -> Void)
    }

    /// How requests and answers are written for the trip. A binary property list
    /// keeps page images as raw bytes.
    enum ModuleWire {
        /// The most templates sent and taken for one folder, on both sides of the connection.
        static let maximumTemplates = AddOnLimits.maximumTemplates

        /// A folder's names, for recognizing a template, with its licence context.
        struct NamesOfFolder: Codable {
            let folder: NamesInFolder
            let licence: LicenceContext
        }

        static func encode(_ value: some Encodable) throws -> Data {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            return try encoder.encode(value)
        }

        static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
            try PropertyListDecoder().decode(type, from: data)
        }
    }
#endif
