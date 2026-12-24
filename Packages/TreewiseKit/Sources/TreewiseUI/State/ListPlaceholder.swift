import Foundation
import TreewiseCore

/// What a list without rows says: the folder is empty, or a search found nothing.
public enum ListPlaceholder {
    /// Returns the text for an empty list with search text `query`, and whether the search
    /// filters by kind, date or size (ADR 0202).
    public static func text(query: String, hasFilters: Bool = false, locale: Locale) -> String {
        let bundle = Bundle.module.localizationBundle(for: locale)
        if hasFilters {
            return query.isEmpty
                ? String(localized: "No results with these filters", bundle: bundle, locale: locale)
                : String(
                    localized: "No results for “\(query)” with these filters", bundle: bundle,
                    locale: locale)
        }
        return query.isEmpty
            ? String(localized: "Folder is empty", bundle: bundle, locale: locale)
            : String(localized: "No results for “\(query)”", bundle: bundle, locale: locale)
    }
}
