//
//  SidebarView.swift
//  atl-crime-dash
//
//  Filter sidebar: report-date presets plus five multi-select dimensions.
//

import SwiftUI

struct SidebarView: View {
    @Bindable var model: DashboardModel
    /// Supplied when the sidebar is presented as a sheet on iPhone.
    var onDone: (() -> Void)?

    var body: some View {
        List {
            Section {
                DateFilterSection(model: model)
            } header: {
                Label("Report Date", systemImage: "calendar")
            }

            ForEach(FilterDimension.allCases) { dimension in
                Section {
                    FilterFacetGroup(model: model, dimension: dimension)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Filters")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Reset all filters", systemImage: "arrow.counterclockwise") {
                    model.resetAll()
                }
                .disabled(!model.hasActiveFilters)
            }
            if let onDone {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
    }
}

// MARK: - Date range

private struct DateFilterSection: View {
    @Bindable var model: DashboardModel

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(DateRangePreset.selectableCases) { preset in
                    PresetChip(title: preset.rawValue,
                               isSelected: model.preset == preset) {
                        model.preset = preset
                    }
                }
            }

            DatePicker("From",
                       selection: $model.startDate,
                       in: DateRangePreset.datasetStart...model.endDate,
                       displayedComponents: .date)
            DatePicker("To",
                       selection: $model.endDate,
                       in: model.startDate...Date(),
                       displayedComponents: .date)
        }
        .font(.subheadline)
        .padding(.vertical, 4)
    }
}

private struct PresetChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
        }
        .buttonStyle(.borderedProminent)
        .tint(isSelected ? Color.accentColor : Color.secondary.opacity(0.22))
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

// MARK: - Categorical facet

/// A collapsible facet.
///
/// Uses `DisclosureGroup` rather than `Section(isExpanded:)`: the collapsible-section
/// header does not reliably accept taps inside a `.sidebar` list, which left every
/// facet stuck closed on iPhone.
private struct FilterFacetGroup: View {
    let model: DashboardModel
    let dimension: FilterDimension

    @State private var isExpanded = false
    @State private var searchText = ""

    private var allOptions: [String] { model.options[dimension] ?? [] }
    private var selectedCount: Int { model.selectedValues(for: dimension).count }

    private var visibleOptions: [String] {
        let selected = model.selectedValues(for: dimension)
        let matches = searchText.isEmpty
            ? allOptions
            : allOptions.filter { $0.localizedCaseInsensitiveContains(searchText) }
        // Keep selected values visible even when they don't match the search.
        let pinned = selected.filter { !matches.contains($0) }
        return pinned.sorted() + matches
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            if allOptions.isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Loading options…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                if dimension.needsSearch {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search \(dimension.title)", text: $searchText)
                            .textFieldStyle(.plain)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                }

                if selectedCount > 0 {
                    Button("Clear \(dimension.title)") { model.clear(dimension) }
                        .font(.caption)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                }

                ForEach(visibleOptions, id: \.self) { value in
                    OptionRow(value: value,
                              isSelected: model.isSelected(value, in: dimension)) {
                        model.toggle(value, in: dimension)
                    }
                }

                if visibleOptions.isEmpty {
                    Text("No matches")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Label(dimension.title, systemImage: dimension.systemImage)
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 4)
                if selectedCount > 0 {
                    Text("\(selectedCount)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
        }
    }
}

private struct OptionRow: View {
    let value: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                Text(value)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
