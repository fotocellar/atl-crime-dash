//
//  DashboardModel.swift
//  atl-crime-dash
//
//  Owns filter state and coordinates every fetch the dashboard needs.
//

import Foundation
import Observation

@MainActor
@Observable
final class DashboardModel {

    // MARK: Filter state

    var preset: DateRangePreset = .last12Months {
        didSet { applyPresetIfNeeded() }
    }
    var startDate: Date = DateRangePreset.last12Months.resolve()?.lowerBound ?? Date() {
        didSet { markCustomIfNeeded(oldValue != startDate) }
    }
    var endDate: Date = DateRangePreset.last12Months.resolve()?.upperBound ?? Date() {
        didSet { markCustomIfNeeded(oldValue != endDate) }
    }
    private(set) var selections: [FilterDimension: Set<String>] = [:]

    // MARK: Results

    private(set) var totalCount = 0
    private(set) var byCrimeAgainst: [CategoryCount] = []
    private(set) var byFirearm: [CategoryCount] = []
    private(set) var byGrouping: [CategoryCount] = []
    private(set) var byDistrict: [CategoryCount] = []
    private(set) var incidents: [CrimeIncident] = []
    private(set) var mapIncidents: [CrimeIncident] = []

    /// Full option lists for the sidebar, fetched once.
    private(set) var options: [FilterDimension: [String]] = [:]

    // MARK: Status

    private(set) var isLoading = false
    private(set) var isLoadingMoreRows = false
    private(set) var errorMessage: String?
    private(set) var lastUpdated: Date?
    /// True when the table is showing a capped slice rather than every matching row.
    var hasMoreRows: Bool { incidents.count < totalCount }

    private let client: ArcGISClient
    private var reloadTask: Task<Void, Never>?
    private var isApplyingPreset = false

    /// Rows pulled per table page, and the ceiling for map pins.
    private let tablePageSize = 250
    /// Matches the layer's own `maxRecordCount`; the map labels itself when capped.
    let mapPinLimit = ArcGISClient.maxRecordCount

    init(client: ArcGISClient = .shared) {
        self.client = client
        for dimension in FilterDimension.allCases { selections[dimension] = [] }
    }

    // MARK: Derived

    var query: CrimeQuery {
        let lower = min(startDate, endDate)
        let upper = max(startDate, endDate)
        return CrimeQuery(dateRange: lower...upper, selections: selections)
    }

    var activeFilterCount: Int { query.activeFilterCount }

    var hasActiveFilters: Bool {
        activeFilterCount > 0 || preset != .last12Months
    }

    func selectedValues(for dimension: FilterDimension) -> Set<String> {
        selections[dimension] ?? []
    }

    func isSelected(_ value: String, in dimension: FilterDimension) -> Bool {
        selections[dimension]?.contains(value) ?? false
    }

    // MARK: Mutation

    func toggle(_ value: String, in dimension: FilterDimension) {
        var set = selections[dimension] ?? []
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
        selections[dimension] = set
        reload()
    }

    func clear(_ dimension: FilterDimension) {
        guard !(selections[dimension] ?? []).isEmpty else { return }
        selections[dimension] = []
        reload()
    }

    func resetAll() {
        for dimension in FilterDimension.allCases { selections[dimension] = [] }
        preset = .last12Months   // didSet applies the range and reloads
    }

    private func applyPresetIfNeeded() {
        guard let range = preset.resolve() else { return } // .custom resolves to nil
        isApplyingPreset = true
        startDate = range.lowerBound
        endDate = range.upperBound
        isApplyingPreset = false
        reload()
    }

    /// Editing a picker directly means the range no longer matches a chip.
    private func markCustomIfNeeded(_ didChange: Bool) {
        guard didChange, !isApplyingPreset else { return }
        if preset != .custom {
            isApplyingPreset = true   // avoid re-entering applyPresetIfNeeded
            preset = .custom
            isApplyingPreset = false
        }
        reload()
    }

    // MARK: Loading

    /// Cancels any in-flight refresh and starts a new one after a short debounce, so
    /// tapping several filter rows in a row issues one round of queries, not five.
    func reload(debounce: Duration = .milliseconds(250)) {
        reloadTask?.cancel()
        let snapshot = query

        reloadTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            await self.load(snapshot)
        }
    }

    /// Loads sidebar option lists, then the first data pass.
    func start() async {
        await loadOptions()
        reload(debounce: .zero)
    }

    private func load(_ snapshot: CrimeQuery) async {
        isLoading = true
        errorMessage = nil

        do {
            // Independent queries, so fan them out rather than awaiting in series.
            async let total = client.count(for: snapshot)
            async let against = client.groupedCounts(for: snapshot, by: CrimeField.crimeAgainst)
            async let firearm = client.groupedCounts(for: snapshot, by: CrimeField.firearmInvolved)
            async let grouping = client.groupedCounts(for: snapshot, by: CrimeField.crimeGrouping)
            async let district = client.groupedCounts(for: snapshot, by: CrimeField.district)
            async let rows = client.incidents(for: snapshot, limit: tablePageSize)
            async let pins = client.incidents(for: snapshot,
                                              limit: mapPinLimit,
                                              requireCoordinates: true)

            let results = try await (total, against, firearm, grouping, district, rows, pins)
            guard !Task.isCancelled else { return }

            totalCount = results.0
            byCrimeAgainst = Self.cleaned(results.1)
            byFirearm = Self.cleaned(results.2).map {
                // Upstream values are lowercase "yes"/"no".
                CategoryCount(label: $0.label.capitalized, count: $0.count)
            }
            byGrouping = Self.cleaned(results.3)
            byDistrict = Self.sortedByDistrict(results.4)
            incidents = results.5
            mapIncidents = results.6.filter { $0.coordinate != nil }
            lastUpdated = Date()
        } catch is CancellationError {
            // Superseded by a newer reload; leave the previous results on screen.
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Appends the next page of table rows.
    func loadMoreRows() async {
        guard !isLoadingMoreRows, hasMoreRows else { return }
        isLoadingMoreRows = true
        defer { isLoadingMoreRows = false }

        do {
            let next = try await client.incidents(for: query,
                                                  offset: incidents.count,
                                                  limit: tablePageSize)
            // Guard against duplicates if filters changed mid-flight.
            let known = Set(incidents.map(\.id))
            incidents.append(contentsOf: next.filter { !known.contains($0.id) })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadOptions() async {
        await withTaskGroup(of: (FilterDimension, [String]).self) { group in
            for dimension in FilterDimension.allCases {
                group.addTask { [client] in
                    let values = (try? await client.allValues(for: dimension)) ?? []
                    return (dimension, values)
                }
            }
            for await (dimension, values) in group {
                options[dimension] = values
            }
        }
    }

    // MARK: Helpers

    /// ArcGIS returns a `null` group for missing values; label it rather than dropping it.
    private static func cleaned(_ counts: [CategoryCount]) -> [CategoryCount] {
        counts
            .map { $0.label.isEmpty ? CategoryCount(label: "Unspecified", count: $0.count) : $0 }
            .sorted { $0.count > $1.count }
    }

    /// Districts are numeric; the line chart needs them in numeric order, not by count.
    private static func sortedByDistrict(_ counts: [CategoryCount]) -> [CategoryCount] {
        counts
            .map { $0.label.isEmpty ? CategoryCount(label: "Unknown", count: $0.count) : $0 }
            .sorted {
                switch (Int($0.label), Int($1.label)) {
                case let (l?, r?): l < r
                case (nil, _?):    false   // "Unknown" sorts last
                case (_?, nil):    true
                default:           $0.label < $1.label
                }
            }
    }
}
