//
//  CrimeIncident.swift
//  atl-crime-dash
//
//  Decoded record + aggregate types returned by the ArcGIS layer.
//

import Foundation
import CoreLocation

/// One row from the crime layer. Rows are charge-level, so a single `incidentNumber`
/// can appear more than once (298,573 rows across 285,827 distinct incidents).
struct CrimeIncident: Identifiable, Hashable, Sendable {
    let objectID: Int
    let incidentNumber: String?
    let reportDate: Date?
    let occurredFromDate: Date?
    let occurredToDate: Date?
    let firearmInvolved: String?
    let crimeGrouping: String?
    let crimeAgainst: String?
    let victimCount: Int?
    let dayOfWeek: String?
    let neighborhood: String?
    let district: Int?
    let nibrsOffense: String?
    let familyViolence: String?
    let streetAddress: String?
    let locationType: String?
    let longitude: Double?
    let latitude: Double?

    var id: Int { objectID }

    /// Non-nil only when the row carries a plausible Atlanta-area coordinate.
    /// A large share of rows are geocoded to 0,0 or left null.
    var coordinate: CLLocationCoordinate2D? {
        guard let longitude, let latitude,
              longitude != 0, latitude != 0,
              (-85.5...(-83.5)).contains(longitude),
              (33.0...34.5).contains(latitude)
        else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var involvesFirearm: Bool {
        firearmInvolved?.caseInsensitiveCompare("yes") == .orderedSame
    }

    init(attributes: [String: ArcGISValue]) {
        func string(_ key: String) -> String? {
            guard let s = attributes[key]?.stringValue, !s.isEmpty else { return nil }
            return s
        }
        func int(_ key: String) -> Int? { attributes[key]?.intValue }
        func double(_ key: String) -> Double? { attributes[key]?.doubleValue }
        /// ArcGIS emits dates as epoch milliseconds. Corrupt rows (year 1015, 2124) are dropped.
        func date(_ key: String) -> Date? {
            guard let ms = attributes[key]?.doubleValue else { return nil }
            let d = Date(timeIntervalSince1970: ms / 1000)
            let lower = Date(timeIntervalSince1970: 0)          // 1970
            let upper = Date().addingTimeInterval(60 * 60 * 24 * 365)
            return (lower...upper).contains(d) ? d : nil
        }

        objectID = int(CrimeField.objectID) ?? Int.random(in: Int.min...(-1))
        incidentNumber = string(CrimeField.incidentNumber)
        reportDate = date(CrimeField.reportDate)
        occurredFromDate = date(CrimeField.occurredFromDate)
        occurredToDate = date(CrimeField.occurredToDate)
        firearmInvolved = string(CrimeField.firearmInvolved)
        crimeGrouping = string(CrimeField.crimeGrouping)
        crimeAgainst = string(CrimeField.crimeAgainst)
        victimCount = int(CrimeField.victimCount)
        dayOfWeek = string(CrimeField.dayOfWeek)
        neighborhood = string(CrimeField.neighborhood)
        district = int(CrimeField.district)
        nibrsOffense = string(CrimeField.nibrsOffense)
        familyViolence = string(CrimeField.familyViolence)
        streetAddress = string(CrimeField.streetAddress)
        locationType = string(CrimeField.locationType)
        longitude = double(CrimeField.longitude)
        latitude = double(CrimeField.latitude)
    }
}

/// One `groupBy` bucket: a category label and its incident count.
struct CategoryCount: Identifiable, Hashable, Sendable {
    let label: String
    let count: Int

    var id: String { label }
}

extension Array where Element == CategoryCount {
    var total: Int { reduce(0) { $0 + $1.count } }

    /// Share of the total, 0...1. Zero when the array is empty.
    func share(of element: CategoryCount) -> Double {
        let t = total
        return t > 0 ? Double(element.count) / Double(t) : 0
    }
}

// MARK: - Loosely typed JSON value

/// ArcGIS returns mixed types per attribute (and `null` for missing values), so
/// attributes decode into this rather than a rigid `Codable` struct.
enum ArcGISValue: Decodable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let d = try? c.decode(Double.self) {
            self = .number(d)
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else {
            self = .null
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let s): s.trimmingCharacters(in: .whitespacesAndNewlines)
        case .number(let d): d == d.rounded() ? String(Int(d)) : String(d)
        case .bool(let b):   b ? "true" : "false"
        case .null:          nil
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let d): d
        case .string(let s): Double(s)
        case .bool, .null:   nil
        }
    }

    var intValue: Int? {
        guard let d = doubleValue, d.isFinite,
              d >= Double(Int.min), d <= Double(Int.max) else { return nil }
        return Int(d)
    }
}
