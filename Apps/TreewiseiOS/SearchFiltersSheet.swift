import SwiftUI
import TreewiseCore
import TreewiseUI

/// The search's filters where the width is compact (ADR 0212): kind, date and size, with
/// Clear for the three. The list behind it follows each choice.
struct SearchFiltersSheet: View {
    @Binding var search: SearchCriteria
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                FilterPicker(
                    label: "Kind", values: SearchKind.allCases, chosen: $search.kind,
                    title: SearchText.title(of:)
                )
                .accessibilityIdentifier("searchKind")
                FilterPicker(
                    label: "Date Modified", values: SearchDate.allCases, chosen: $search.date,
                    title: SearchText.title(of:)
                )
                .accessibilityIdentifier("searchDate")
                FilterPicker(
                    label: "Size", values: SearchSize.allCases, chosen: $search.size,
                    title: SearchText.title(of:)
                )
                .accessibilityIdentifier("searchSize")
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear") { search = SearchCriteria(text: search.text) }
                        .disabled(!search.hasFilters)
                        .accessibilityIdentifier("searchClear")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
