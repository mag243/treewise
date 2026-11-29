import Foundation

/// How the settings are kept in their store: as text, a choice's raw value or JSON.
extension BrowserSettings {
    /// A setting kept as a JSON list of names, empty when there is none.
    static func names(at key: String, in store: any SettingsStoring) -> Set<String> {
        Set(decoded([String].self, at: key, in: store) ?? [])
    }

    /// A setting kept as one of a choice's raw values, or nil when there is none or it is
    /// not one of them.
    static func choice<Value: RawRepresentable<String>>(
        at key: String, in store: any SettingsStoring
    ) -> Value? {
        store.setting(key).flatMap { Value(rawValue: $0) }
    }

    /// A setting that is on unless turned off, kept as `false`, or as `0` by a boolean.
    static func isOn(_ text: String?) -> Bool {
        text != "false" && text != "0"
    }

    /// A setting kept as JSON, or nil when there is none or it cannot be read.
    static func decoded<Value: Decodable>(
        _ type: Value.Type, at key: String, in store: any SettingsStoring
    ) -> Value? {
        store.setting(key).flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }

    /// A value as the JSON text a setting keeps.
    static func json<Value: Encodable>(_ value: Value) -> String? {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }
}
