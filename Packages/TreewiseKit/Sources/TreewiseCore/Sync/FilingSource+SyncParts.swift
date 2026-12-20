import Foundation

/// What Treewise learns from a folder as parts that merge on their own (ADR 0144, ADR 0186):
/// that the folder is pointed at, its years, the names left out, and each folder ticked or
/// not. They are among the parts of the folder's settings.
extension FilingSource {
    private enum Part {
        static let pointedAt = "filing"
        static let years = "filing/years"
        static let device = "filing/device"
        static let leftOutNames = "filing/leftOutNames"
        static let leftOut = "filing/leftOut/"
        static let keptIn = "filing/keptIn/"
        /// The years' value for all of them: a part without a value is one that is gone.
        static let allYears = JSONValue.string("all")
    }

    /// The choice as parts.
    var syncParts: [String: JSONValue] {
        var parts: [String: JSONValue] = [
            Part.pointedAt: .bool(true),
            Part.years: years.map { .number(Double($0)) } ?? Part.allYears,
            Part.leftOutNames: .array(leftOutNames.map(JSONValue.string)),
        ]
        parts[Part.device] = device.map(JSONValue.string)
        for folder in leftOut { parts[Part.leftOut + FolderSettings.member(folder)] = .bool(true) }
        for folder in keptIn { parts[Part.keptIn + FolderSettings.member(folder)] = .bool(true) }
        return parts
    }

    /// The choice from the parts of a folder's settings; nil for a folder not pointed at,
    /// whatever else is said of it.
    init?(syncParts parts: [String: JSONValue]) {
        guard parts[Part.pointedAt] == .bool(true) else { return nil }
        let years = parts[Part.years]
        self.init(
            years: years == Part.allYears ? nil : years?.decoded(as: Int.self) ?? Self.usualYears,
            device: parts[Part.device]?.decoded(as: String.self))
        leftOutNames = parts[Part.leftOutNames]?.decoded(as: [String].self) ?? []
        for (part, value) in parts where value == .bool(true) {
            if let folder = part.after(Part.leftOut).flatMap(FolderSettings.names) {
                leftOut.insert(folder)
            } else if let folder = part.after(Part.keptIn).flatMap(FolderSettings.names) {
                keptIn.insert(folder)
            }
        }
    }
}
