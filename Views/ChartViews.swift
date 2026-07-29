//
//  ChartViews.swift
//  atl-crime-dash
//
//  KPI cards, donut, pie, bar and district area charts.
//

import SwiftUI
import Charts

// MARK: - Shared chrome

/// Card container used by every panel so spacing and background stay consistent.
struct DashboardCard<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A material rather than Color(.systemGray6): that UIKit color does not
        // exist on macOS and would break the Mac build.
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(0.08))
        )
    }
}

struct EmptyChartState: View {
    var message = "No incidents match these filters."

    var body: some View {
        Text(message)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 120)
    }
}

/// Stable color per category so a series keeps its color as filters change.
enum CrimePalette {
    static let colors: [Color] = [
        .blue, .orange, .green, .purple, .pink, .teal, .indigo, .mint, .red, .cyan
    ]

    static func color(for label: String, in labels: [String]) -> Color {
        guard let index = labels.firstIndex(of: label) else { return .gray }
        return colors[index % colors.count]
    }
}

// MARK: - 1. Counts of IncidentNumber by Crime_Against

struct CrimeAgainstMetricsView: View {
    let counts: [CategoryCount]
    let total: Int
    let isLoading: Bool

    private let columns = [GridItem(.adaptive(minimum: 180), spacing: 14)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            MetricCard(title: "Total Incidents",
                       value: total.formatted(.number.grouping(.automatic)),
                       tint: .accentColor,
                       isLoading: isLoading)

            ForEach(counts) { item in
                MetricCard(title: item.label,
                           value: item.count.formatted(.number.grouping(.automatic)),
                           footnote: percentText(for: item),
                           tint: CrimePalette.color(for: item.label, in: counts.map(\.label)),
                           isLoading: isLoading)
            }
        }
    }

    private func percentText(for item: CategoryCount) -> String? {
        guard total > 0 else { return nil }
        return (Double(item.count) / Double(total)).formatted(.percent.precision(.fractionLength(1)))
            + " of total"
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    var footnote: String?
    var tint: Color = .accentColor
    var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .contentTransition(.numericText())
                .redacted(reason: isLoading ? .placeholder : [])
            if let footnote {
                Text(footnote).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .leading) {
            Rectangle().fill(tint).frame(width: 4)
                .clipShape(RoundedRectangle(cornerRadius: 2))
        }
    }
}

// MARK: - 2. Donut: incidents by Crime_Against with percentages

struct CrimeAgainstDonutChart: View {
    let counts: [CategoryCount]

    private var total: Int { counts.total }
    private var labels: [String] { counts.map(\.label) }

    var body: some View {
        DashboardCard(title: "Incidents by Crime Against",
                      subtitle: "Share of all matching incidents") {
            if counts.isEmpty {
                EmptyChartState()
            } else {
                Chart(counts) { item in
                    SectorMark(
                        angle: .value("Incidents", item.count),
                        innerRadius: .ratio(0.58),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(by: .value("Crime Against", item.label))
                    .annotation(position: .overlay) {
                        let share = Double(item.count) / Double(max(total, 1))
                        if share > 0.05 {
                            Text(share.formatted(.percent.precision(.fractionLength(0))))
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                    }
                }
                .chartForegroundStyleScale(
                    domain: labels,
                    range: labels.map { CrimePalette.color(for: $0, in: labels) }
                )
                .chartLegend(position: .bottom, spacing: 12)
                .frame(height: 260)
                .overlay {
                    // Center label sits in the donut hole.
                    VStack(spacing: 2) {
                        Text(total.formatted(.number.notation(.compactName)))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                        Text("incidents").font(.caption2).foregroundStyle(.secondary)
                    }
                    .offset(y: -22)
                }
            }
        }
    }
}

// MARK: - 3. Pie: incidents by FireArmInvolved

struct FirearmPieChart: View {
    let counts: [CategoryCount]

    private var total: Int { counts.total }

    var body: some View {
        DashboardCard(title: "Firearm Involved",
                      subtitle: "Incidents where a firearm was reported") {
            if counts.isEmpty {
                EmptyChartState()
            } else {
                Chart(counts) { item in
                    SectorMark(
                        angle: .value("Incidents", item.count),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(by: .value("Firearm", item.label))
                    .annotation(position: .overlay) {
                        let share = Double(item.count) / Double(max(total, 1))
                        if share > 0.05 {
                            Text(share.formatted(.percent.precision(.fractionLength(1))))
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                    }
                }
                .chartForegroundStyleScale(
                    domain: ["Yes", "No"],
                    range: [Color.red, Color.green]
                )
                .chartLegend(position: .bottom, spacing: 12)
                .frame(height: 260)
            }
        }
    }
}

// MARK: - 4. Bar: incidents by Crime Grouping

struct CrimeGroupingBarChart: View {
    let counts: [CategoryCount]

    /// 29 groupings is too many to read at once; show the leaders.
    private var top: [CategoryCount] { Array(counts.prefix(12)) }

    var body: some View {
        DashboardCard(title: "Incidents by Crime Grouping",
                      subtitle: top.count < counts.count
                        ? "Top \(top.count) of \(counts.count) groupings"
                        : nil) {
            if counts.isEmpty {
                EmptyChartState()
            } else {
                Chart(top) { item in
                    BarMark(
                        x: .value("Incidents", item.count),
                        y: .value("Grouping", item.label)
                    )
                    .cornerRadius(4)
                    .foregroundStyle(Color.accentColor.gradient)
                    .annotation(position: .trailing, alignment: .leading) {
                        Text(item.count.formatted(.number.notation(.compactName)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(preset: .extended, position: .leading) { _ in
                        AxisValueLabel(horizontalSpacing: 8)
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = value.as(Int.self) {
                                Text(n.formatted(.number.notation(.compactName)))
                            }
                        }
                    }
                }
                .frame(height: max(260, CGFloat(top.count) * 26))
            }
        }
    }
}

// MARK: - 5. Line/area: incidents by DISTRICT

struct DistrictAreaChart: View {
    let counts: [CategoryCount]

    var body: some View {
        DashboardCard(title: "Incidents by District",
                      subtitle: "APD zone districts, in numeric order") {
            if counts.isEmpty {
                EmptyChartState()
            } else {
                Chart(counts) { item in
                    AreaMark(
                        x: .value("District", item.label),
                        y: .value("Incidents", item.count)
                    )
                    .foregroundStyle(
                        .linearGradient(
                            colors: [Color.accentColor.opacity(0.45), Color.accentColor.opacity(0.04)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("District", item.label),
                        y: .value("Incidents", item.count)
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("District", item.label),
                        y: .value("Incidents", item.count)
                    )
                    .foregroundStyle(Color.accentColor)
                    .symbolSize(50)
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = value.as(Int.self) {
                                Text(n.formatted(.number.notation(.compactName)))
                            }
                        }
                    }
                }
                .frame(height: 260)
            }
        }
    }
}
