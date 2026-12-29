import SwiftUI
import TreewiseCore
import TreewiseUI

/// The bar above a folder's list while the user searches (ADR 0202, ADR 0212): whether to
/// look in the subfolders too, the filters, and how far the search is. Where it has the room,
/// everything on one line as on the Mac; else This Folder | Subfolders with a button Filters.
struct SearchBar: View {
    private static let padding: CGFloat = 8
    private static let spacing: CGFloat = 10
    /// The room the line keeps for the count, so that a longer count does not turn it into
    /// the narrow form.
    private static let countWidth: CGFloat = 170

    let browser: BrowserState
    let tab: TabModel.ID
    /// How many items the list shows.
    let results: Int
    /// Whether the width is compact, where the bar is always narrow.
    let isCompact: Bool
    /// Opens the sheet with the filters.
    let showFilters: () -> Void
    /// Gives the search field the keyboard.
    let find: () -> Void

    private var content: TreewiseUI.TabContent { browser.content(of: tab) }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if isCompact {
                    narrow
                } else {
                    ViewThatFits(in: .horizontal) {
                        wide
                        narrow
                    }
                }
            }
            .controlSize(.small)
            .padding(.horizontal, FolderTableColumn.margin)
            .padding(.vertical, Self.padding)
            Divider()
        }
    }

    // MARK: - On one line

    private var wide: some View {
        HStack(spacing: Self.spacing) {
            Toggle("Subfolders", isOn: subfolders)
                .toggleStyle(CheckboxStyle())
                .accessibilityIdentifier("searchSubfolders")
            FilterMenu("Kind", SearchKind.allCases, search.kind, title: SearchText.title(of:))
                .accessibilityIdentifier("searchKind")
            FilterMenu(
                "Date Modified", SearchDate.allCases, search.date, title: SearchText.title(of:)
            )
            .accessibilityIdentifier("searchDate")
            FilterMenu("Size", SearchSize.allCases, search.size, title: SearchText.title(of:))
                .accessibilityIdentifier("searchSize")
            Button("Clear") { browser.clearSearch(in: tab) }
                .accessibilityIdentifier("searchClear")
                // Its room stays, so that the bar keeps its form.
                .shown(content.search.isActive)
            Spacer(minLength: 0)
            count
                .frame(minWidth: 0, idealWidth: Self.countWidth, alignment: .trailing)
            stop.shown(content.isSearching)
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Narrow

    private var narrow: some View {
        VStack(alignment: .leading, spacing: Self.padding) {
            HStack(spacing: Self.spacing) {
                Picker("Search In", selection: subfolders) {
                    Text("This Folder").tag(false)
                    Text("Subfolders").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("searchScope")
                Button(action: showFilters) {
                    FilterLabel(
                        text: SearchText.filters(on: content.search.filterCount),
                        isOn: content.search.hasFilters, isMenu: false)
                }
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityIdentifier("searchFilters")
            }
            if content.search.isActive {
                HStack {
                    count
                    Spacer(minLength: 0)
                    stop.shown(content.isSearching)
                }
            }
        }
        .font(.subheadline)
    }

    // MARK: - Both

    private var count: some View {
        Text(verbatim: content.search.isActive ? SearchText.count(results, of: content) : "")
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .monospacedDigit()
            .accessibilityIdentifier("searchCount")
    }

    private var stop: some View {
        Button("Stop") { browser.stopSearch(in: tab) }
            .accessibilityIdentifier("searchStop")
    }

    private var subfolders: Binding<Bool> {
        Binding(
            get: { browser.searchesSubfolders(in: tab) },
            set: {
                browser.setSearchesSubfolders($0, in: tab)
                // Chosen before anything is asked, so typing follows; on iPadOS 27 the
                // field loses the keyboard with the tap.
                if !content.search.isActive { find() }
            })
    }

    private var search: Binding<SearchCriteria> { browser.search(in: tab) }
}

extension BrowserState {
    /// What a tab searches for, for a control to change.
    func search(in tab: TabModel.ID) -> Binding<SearchCriteria> {
        Binding(
            get: { self.content(of: tab).search }, set: { self.setSearch($0, in: tab) })
    }
}

/// One filter as a menu, which says what is chosen and stands out when it filters.
private struct FilterMenu<Value: Hashable>: View {
    private let label: LocalizedStringKey
    private let values: [Value]
    @Binding private var chosen: Value?
    private let title: (Value?) -> String

    init(
        _ label: LocalizedStringKey, _ values: [Value], _ chosen: Binding<Value?>,
        title: @escaping (Value?) -> String
    ) {
        self.label = label
        self.values = values
        _chosen = chosen
        self.title = title
    }

    var body: some View {
        Menu {
            FilterPicker(label: label, values: values, chosen: $chosen, title: title)
                .pickerStyle(.inline)
        } label: {
            FilterLabel(text: title(chosen), isOn: chosen != nil, isMenu: true)
        }
        .fixedSize()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: title(chosen)))
    }
}

/// The choice among a filter's values, any of them first.
struct FilterPicker<Value: Hashable>: View {
    let label: LocalizedStringKey
    let values: [Value]
    @Binding var chosen: Value?
    let title: (Value?) -> String

    var body: some View {
        Picker(label, selection: $chosen) {
            Text(verbatim: title(nil)).tag(Value?.none)
            ForEach(values, id: \.self) { value in
                Text(verbatim: title(value)).tag(Value?.some(value))
            }
        }
    }
}

/// A filter's button: filled, and in the accent colour and heavier when it is on.
private struct FilterLabel: View {
    private static let sidePadding: CGFloat = 10
    private static let padding: CGFloat = 5
    private static let spacing: CGFloat = 4
    private static let fillOpacity = 0.15

    let text: String
    let isOn: Bool
    /// Whether it opens a menu, which a chevron says.
    let isMenu: Bool

    var body: some View {
        HStack(spacing: Self.spacing) {
            Text(verbatim: text).lineLimit(1)
            if isMenu { Image(systemName: "chevron.down").imageScale(.small) }
        }
        .fontWeight(isOn ? .semibold : .regular)
        .foregroundStyle(isOn ? Color.accentColor : .primary)
        .padding(.horizontal, Self.sidePadding)
        .padding(.vertical, Self.padding)
        .background(
            isOn ? Color.accentColor.opacity(Self.fillOpacity) : Color(.tertiarySystemFill),
            in: .capsule
        )
        .contentShape(.capsule)
    }
}

/// A checkbox before its label, as the Mac's; iOS has none of its own.
private struct CheckboxStyle: ToggleStyle {
    private static let spacing: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: Self.spacing) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? Color.accentColor : .secondary)
                    .imageScale(.large)
                configuration.label
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

extension View {
    /// Shows the view, or keeps its room without it.
    fileprivate func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0).disabled(!isShown).accessibilityHidden(!isShown)
    }
}
