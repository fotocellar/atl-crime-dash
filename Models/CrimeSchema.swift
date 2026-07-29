//
//  CrimeSchema.swift
//  atl-crime-dash
//
//  Field names and filter dimensions for the APD AxonCrimeData_XYTable layer.
//

import Foundation

// MARK: - Service field names

/// Literal column names on the ArcGIS layer. Kept in one place because several are
/// misspelled or inconsistently cased upstream (`FireArmInvolved`, `NhoodName`).
enum CrimeField {
    static let objectID = "OBJECTID"
    static let incidentNumber = "IncidentNumber"
    static let reportDate = "ReportDate"
    static let occurredFromDate = "OccurredFromDate"
    static let occurredToDate = "OccurredToDate"
    static let firearmInvolved = "FireArmInvolved"
    /// The layer has no `Crime_Grouping` column; `NIBRS_Bucket` holds those groupings
    /// ("Theft From Auto", "Assault Offenses", …) and is what the dashboard displays.
    static let crimeGrouping = "NIBRS_Bucket"
    static let crimeAgainst = "Crime_Against"
    static let victimCount = "Vic_Count"
    static let dayOfWeek = "Day_of_the_week"
    static let neighborhood = "NhoodName"
    static let district = "DISTRICT"
    static let nibrsOffense = "NIBRS_Offense"
    static let familyViolence = "GAFamilyViolenceIndicator"
    static let streetAddress = "StreetAddress"
    static let locationType = "LocationType"
    static let longitude = "Longitude"
    static let latitude = "Latitude"

    /// Every column the incident table and map need.
    static let tableFields: [String] = [
        objectID, incidentNumber, reportDate, occurredFromDate, occurredToDate,
        firearmInvolved, crimeGrouping, crimeAgainst, victimCount, dayOfWeek,
        neighborhood, district, nibrsOffense, familyViolence, streetAddress,
        locationType, longitude, latitude
    ]
}

// MARK: - Filter dimensions

/// The categorical dimensions the sidebar can filter on.
enum FilterDimension: String, CaseIterable, Identifiable, Sendable {
    case crimeAgainst
    case crimeGrouping
    case nibrsOffense
    case neighborhood
    case locationType

    var id: String { rawValue }

    /// Column this dimension filters and groups by.
    var field: String {
        switch self {
        case .crimeAgainst:  CrimeField.crimeAgainst
        case .crimeGrouping: CrimeField.crimeGrouping
        case .nibrsOffense:  CrimeField.nibrsOffense
        case .neighborhood:  CrimeField.neighborhood
        case .locationType:  CrimeField.locationType
        }
    }

    var title: String {
        switch self {
        case .crimeAgainst:  "Crime Against"
        case .crimeGrouping: "Crime Grouping"
        case .nibrsOffense:  "NIBRS Offense"
        case .neighborhood:  "Neighborhood"
        case .locationType:  "Location Type"
        }
    }

    var systemImage: String {
        switch self {
        case .crimeAgainst:  "person.crop.circle"
        case .crimeGrouping: "square.grid.2x2"
        case .nibrsOffense:  "doc.text"
        case .neighborhood:  "map"
        case .locationType:  "building.2"
        }
    }

    /// Dimensions with hundreds of options get a search field in the sidebar.
    var needsSearch: Bool {
        switch self {
        case .neighborhood, .nibrsOffense, .locationType, .crimeGrouping: true
        case .crimeAgainst: false
        }
    }
}

// MARK: - Date presets

/// Preset report-date ranges offered as chips above the pickers.
enum DateRangePreset: String, CaseIterable, Identifiable, Sendable {
    case allTime = "All time"
    case last30Days = "Last 30 days"
    case last90Days = "Last 90 days"
    case last12Months = "Last 12 months"
    case yearToDate = "Year to date"
    case custom = "Custom"

    var id: String { rawValue }

    /// Chips the user can tap; `.custom` is only ever set by editing a date picker.
    static var selectableCases: [DateRangePreset] {
        allCases.filter { $0 != .custom }
    }

    /// Earliest sane report date in the layer. The raw data contains corrupt
    /// timestamps (years 1015 and 2124), so "All time" is clamped rather than unbounded.
    static let datasetStart: Date = {
        var c = DateComponents()
        c.year = 1992; c.month = 1; c.day = 1
        return Calendar.current.date(from: c) ?? Date(timeIntervalSince1970: 694_224_000)
    }()

    /// Resolves the preset to a concrete closed range of days.
    func resolve(now: Date = Date()) -> ClosedRange<Date>? {
        let cal = Calendar.current
        let end = cal.startOfDay(for: now)

        let start: Date? = switch self {
        case .allTime:      cal.startOfDay(for: Self.datasetStart)
        case .last30Days:   cal.date(byAdding: .day, value: -29, to: end)
        case .last90Days:   cal.date(byAdding: .day, value: -89, to: end)
        case .last12Months: cal.date(byAdding: .month, value: -12, to: end)
        case .yearToDate:   cal.date(from: cal.dateComponents([.year], from: end))
        case .custom:       nil
        }

        guard let start, start <= end else { return nil }
        return start...end
    }
}
