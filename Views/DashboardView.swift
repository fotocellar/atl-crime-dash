//
//  DashboardView.swift
//  atl-crime-dash
//
//  The presentation pane: metrics, charts, map and table.
//

import SwiftUI

struct DashboardView: View {
    let model: DashboardModel

    /// Side-by-side charts on Mac/iPad, stacked on iPhone.
    private let pairColumns = [GridItem(.adaptive(minimum: 340), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if let errorMessage = model.errorMessage {
                    ErrorBanner(message: errorMessage) { model.reload(debounce: .zero) }
                }

                // 1. Counts of IncidentNumber by Crime_Against
                CrimeAgainstMetricsView(counts: model.byCrimeAgainst,
                                        total: model.totalCount,
                                        isLoading: model.isLoading)

                // 2 & 3. Donut by Crime_Against, pie by FireArmInvolved
                LazyVGrid(columns: pairColumns, spacing: 16) {
                    CrimeAgainstDonutChart(counts: model.byCrimeAgainst)
                    FirearmPieChart(counts: model.byFirearm)
                }

                // 4. Bar by Crime Grouping
                CrimeGroupingBarChart(counts: model.byGrouping)

                // 5. Line/area by DISTRICT
                DistrictAreaChart(counts: model.byDistrict)

                // 7. Interactive map
                IncidentMapView(incidents: model.mapIncidents, pinLimit: model.mapPinLimit)

                // 6. Detail table
                IncidentTableView(incidents: model.incidents,
                                  totalCount: model.totalCount,
                                  isLoadingMore: model.isLoadingMoreRows,
                                  hasMore: model.hasMoreRows,
                                  loadMore: model.loadMoreRows)
            }
            .padding(16)
        }
        .background(Color.primary.opacity(0.03))
        .navigationTitle("ATL Crime Dashboard")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    model.reload(debounce: .zero)
                }
                .disabled(model.isLoading)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(dateRangeText)
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 6) {
                    if model.activeFilterCount > 0 {
                        Text("\(model.activeFilterCount) filter\(model.activeFilterCount == 1 ? "" : "s") applied")
                    }
                    if let updated = model.lastUpdated {
                        Text("· Updated \(updated.formatted(date: .omitted, time: .shortened))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isLoading {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var dateRangeText: String {
        let range = model.query.dateRange
        let label = model.preset == .custom ? "Custom range" : model.preset.rawValue
        return "\(label): \(range.lowerBound.formatted(date: .abbreviated, time: .omitted))"
            + " – \(range.upperBound.formatted(date: .abbreviated, time: .omitted))"
    }
}

struct ErrorBanner: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Couldn't load crime data").font(.subheadline.bold())
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Retry", action: retry).buttonStyle(.bordered)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
