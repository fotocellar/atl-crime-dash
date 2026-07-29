//
//  CrimeQuery.swift
//  atl-crime-dash
//
//  Immutable snapshot of the sidebar selections + SQL where-clause construction.
//

import Foundation

/// A value-type snapshot of every active filter. Passed to the API client so network
/// work never reads live `@Observable` state off the main actor.
struct CrimeQuery: Equatable, Hashable, Sendable {
    var dateRange: ClosedRange<Date>
    var selections: [FilterDimension: Set<String>]

    init(dateRange: ClosedRange<Date>? = nil,
         selections: [FilterDimension: Set<String>] = [:]) {
        self.dateRange = dateRange
            ?? DateRangePreset.last12Months.resolve()
            ?? Date()...Date()
        self.selections = selections
    }

    var activeFilterCount: Int {
        selections.values.reduce(0) { $0 + $1.count }
    }

    // MARK: SQL

    /// ArcGIS `timestamp` literals are UTC and must not be localized.
    private static let sqlFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    /// Escapes a value for a single-quoted SQL literal by doubling embedded quotes.
    /// Neighborhood names legitimately contain apostrophes (e.g. "Bolton O'Hara").
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "'", with: "''")
    }

    /// Builds the full `where` clause for the current selections.
    /// Returns `1=1` when nothing is constrained.
    func whereClause(excluding excluded: FilterDimension? = nil) -> String {
        var clauses: [String] = []

        // Report date is inclusive of the whole end day.
        let cal = Calendar.current
        let start = cal.startOfDay(for: dateRange.lowerBound)
        let endExclusive = cal.date(byAdding: .day, value: 1,
                                    to: cal.startOfDay(for: dateRange.upperBound))
            ?? dateRange.upperBound
        clauses.append("""
            \(CrimeField.reportDate) >= timestamp '\(Self.sqlFormatter.string(from: start))' \
            AND \(CrimeField.reportDate) < timestamp '\(Self.sqlFormatter.string(from: endExclusive))'
            """)

        for dimension in FilterDimension.allCases where dimension != excluded {
            guard let values = selections[dimension], !values.isEmpty else { continue }
            let list = values.sorted()
                .map { "'\(Self.escape($0))'" }
                .joined(separator: ",")
            clauses.append("\(dimension.field) IN (\(list))")
        }

        return clauses.isEmpty ? "1=1" : clauses.joined(separator: " AND ")
    }
}
