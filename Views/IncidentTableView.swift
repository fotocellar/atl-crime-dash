//
//  IncidentTableView.swift
//  atl-crime-dash
//
//  Horizontally scrollable incident table with every requested column.
//

import SwiftUI

struct IncidentTableView: View {
    let incidents: [CrimeIncident]
    let totalCount: Int
    let isLoadingMore: Bool
    let hasMore: Bool
    let loadMore: () async -> Void

    var body: some View {
        DashboardCard(title: "Incident Detail",
                      subtitle: subtitle) {
            if incidents.isEmpty {
                EmptyChartState()
            } else {
                // Both axes scroll inside a fixed-height box. A horizontal-only
                // ScrollView does not clip vertically, so the rows would otherwise
                // paint straight over the rest of the dashboard.
                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        TableRowView(cells: IncidentColumn.allCases.map(\.title),
                                     isHeader: true)
                        Divider()

                        ForEach(incidents) { incident in
                            TableRowView(
                                cells: IncidentColumn.allCases.map { $0.value(for: incident) }
                            )
                            Divider().opacity(0.4)
                        }
                    }
                    .padding(.bottom, 4)
                }
                .frame(height: 420)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                if hasMore {
                    Button {
                        Task { await loadMore() }
                    } label: {
                        if isLoadingMore {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Loading…")
                            }
                        } else {
                            Text("Load 250 more")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoadingMore)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var subtitle: String {
        guard totalCount > 0 else { return "No matching records" }
        return "Showing \(incidents.count.formatted()) of \(totalCount.formatted()) records"
    }
}

// MARK: - Row

private struct TableRowView: View {
    let cells: [String]
    var isHeader = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(zip(IncidentColumn.allCases, cells)), id: \.0) { column, text in
                Text(text)
                    .font(isHeader ? .caption.bold() : .caption)
                    .foregroundStyle(isHeader ? .primary : .secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: column.width, alignment: column.alignment)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
            }
        }
        .background(isHeader ? Color.secondary.opacity(0.12) : .clear)
    }
}

// MARK: - Columns

enum IncidentColumn: String, CaseIterable, Identifiable, Hashable {
    case reportDate, occurredFrom, occurredTo, firearm, crimeGrouping, crimeAgainst
    case victimCount, dayOfWeek, neighborhood, district, nibrsOffense
    case familyViolence, streetAddress, locationType, longitude, latitude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reportDate:     "ReportDate"
        case .occurredFrom:   "OccurredFromDate"
        case .occurredTo:     "OccurredToDate"
        case .firearm:        "FireArmInvolved"
        case .crimeGrouping:  "Crime Grouping"
        case .crimeAgainst:   "Crime_Against"
        case .victimCount:    "Vic_Count"
        case .dayOfWeek:      "Day_of_the_week"
        case .neighborhood:   "NhoodName"
        case .district:       "DISTRICT"
        case .nibrsOffense:   "NIBRS_Offense"
        case .familyViolence: "GAFamilyViolenceIndicator"
        case .streetAddress:  "StreetAddress"
        case .locationType:   "LocationType"
        case .longitude:      "Longitude"
        case .latitude:       "Latitude"
        }
    }

    var width: CGFloat {
        switch self {
        case .reportDate, .occurredFrom, .occurredTo: 130
        case .firearm, .victimCount, .district:       92
        case .familyViolence:                         180
        case .streetAddress:                          200
        case .crimeGrouping, .nibrsOffense,
             .neighborhood, .locationType:            160
        case .crimeAgainst, .dayOfWeek:               110
        case .longitude, .latitude:                   96
        }
    }

    var alignment: Alignment {
        switch self {
        case .victimCount, .district, .longitude, .latitude: .trailing
        default: .leading
        }
    }

    private static let dateFormat = Date.FormatStyle(date: .numeric, time: .shortened)

    func value(for incident: CrimeIncident) -> String {
        func text(_ s: String?) -> String { s ?? "—" }
        func date(_ d: Date?) -> String { d.map { $0.formatted(Self.dateFormat) } ?? "—" }
        func coord(_ v: Double?) -> String {
            v.map { $0.formatted(.number.precision(.fractionLength(4))) } ?? "—"
        }

        return switch self {
        case .reportDate:     date(incident.reportDate)
        case .occurredFrom:   date(incident.occurredFromDate)
        case .occurredTo:     date(incident.occurredToDate)
        case .firearm:        text(incident.firearmInvolved?.capitalized)
        case .crimeGrouping:  text(incident.crimeGrouping)
        case .crimeAgainst:   text(incident.crimeAgainst)
        case .victimCount:    incident.victimCount.map(String.init) ?? "—"
        case .dayOfWeek:      text(incident.dayOfWeek)
        case .neighborhood:   text(incident.neighborhood)
        case .district:       incident.district.map(String.init) ?? "—"
        case .nibrsOffense:   text(incident.nibrsOffense)
        case .familyViolence: text(incident.familyViolence?.capitalized)
        case .streetAddress:  text(incident.streetAddress)
        case .locationType:   text(incident.locationType)
        case .longitude:      coord(incident.longitude)
        case .latitude:       coord(incident.latitude)
        }
    }
}
