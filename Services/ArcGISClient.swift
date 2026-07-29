//
//  ArcGISClient.swift
//  atl-crime-dash
//
//  Networking against the APD OpenDataWebsite_Crime_view FeatureServer.
//

import Foundation

enum ArcGISError: LocalizedError {
    case badResponse(status: Int)
    case service(message: String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let status):
            "The crime data service returned HTTP \(status)."
        case .service(let message):
            message
        }
    }
}

/// Read-only client for the Atlanta PD crime layer.
///
/// All queries POST form-encoded bodies: `where` clauses with 200+ neighborhood names
/// blow past practical URL length limits.
actor ArcGISClient {
    static let shared = ArcGISClient()

    private let endpoint = URL(string: """
        https://services3.arcgis.com/Et5Qfajgiyosiw4d/arcgis/rest/services/\
        OpenDataWebsite_Crime_view/FeatureServer/0/query
        """)!

    /// Server-side cap for this layer.
    static let maxRecordCount = 2000

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadRevalidatingCacheData
        session = URLSession(configuration: config)
    }

    // MARK: - Public queries

    /// Total row count matching the query.
    func count(for query: CrimeQuery) async throws -> Int {
        let response: CountResponse = try await post([
            "where": query.whereClause(),
            "returnCountOnly": "true"
        ])
        return response.count ?? 0
    }

    /// Server-side `GROUP BY` producing counts per distinct value of `field`.
    ///
    /// - Parameter excluding: pass a dimension to drop its own selections from the
    ///   where clause, so a sidebar facet keeps showing unselected options.
    func groupedCounts(
        for query: CrimeQuery,
        by field: String,
        excluding: FilterDimension? = nil,
        limit: Int? = nil
    ) async throws -> [CategoryCount] {
        var params: [String: String] = [
            "where": query.whereClause(excluding: excluding),
            "groupByFieldsForStatistics": field,
            "outStatistics": Self.countStatistic,
            "orderByFields": "value DESC"
        ]
        if let limit { params["resultRecordCount"] = String(limit) }

        let response: FeatureResponse = try await post(params)
        try Self.throwIfServiceError(response)

        return (response.features ?? []).compactMap { feature in
            let attrs = feature.attributes
            guard let count = attrs["value"]?.intValue else { return nil }
            // Group value comes back under the grouped field's own name; ArcGIS
            // lowercases it for some layers, so match case-insensitively.
            let label = attrs.first { $0.key.caseInsensitiveCompare(field) == .orderedSame }?
                .value.stringValue
            return CategoryCount(label: label ?? "Unspecified", count: count)
        }
    }

    /// A page of full incident rows, newest report date first.
    func incidents(
        for query: CrimeQuery,
        offset: Int = 0,
        limit: Int = 250,
        requireCoordinates: Bool = false
    ) async throws -> [CrimeIncident] {
        var whereClause = query.whereClause()
        if requireCoordinates {
            // Skip rows geocoded to null island so the map isn't dragged to 0,0.
            whereClause += " AND \(CrimeField.latitude) IS NOT NULL"
                + " AND \(CrimeField.longitude) IS NOT NULL"
                + " AND \(CrimeField.latitude) <> 0 AND \(CrimeField.longitude) <> 0"
        }

        let response: FeatureResponse = try await post([
            "where": whereClause,
            "outFields": CrimeField.tableFields.joined(separator: ","),
            "orderByFields": "\(CrimeField.reportDate) DESC, \(CrimeField.objectID) DESC",
            "resultOffset": String(offset),
            "resultRecordCount": String(min(limit, Self.maxRecordCount)),
            "returnGeometry": "false"
        ])
        try Self.throwIfServiceError(response)

        return (response.features ?? []).map { CrimeIncident(attributes: $0.attributes) }
    }

    /// Distinct values for a dimension across the whole dataset, used to populate
    /// the sidebar option lists once at launch.
    func allValues(for dimension: FilterDimension) async throws -> [String] {
        let response: FeatureResponse = try await post([
            "where": "1=1",
            "outFields": dimension.field,
            "returnDistinctValues": "true",
            "orderByFields": dimension.field,
            "returnGeometry": "false",
            "resultRecordCount": String(Self.maxRecordCount)
        ])
        try Self.throwIfServiceError(response)

        let values = (response.features ?? []).compactMap {
            $0.attributes[dimension.field]?.stringValue
        }
        return Array(Set(values.filter { !$0.isEmpty })).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    // MARK: - Transport

    private static let countStatistic = """
        [{"statisticType":"count","onStatisticField":"\(CrimeField.objectID)",\
        "outStatisticFieldName":"value"}]
        """

    private func post<T: Decodable>(_ params: [String: String]) async throws -> T {
        var body = params
        body["f"] = "json"

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8",
                         forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formEncode(body)

        let (data, response) = try await session.data(for: request)

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ArcGISError.badResponse(status: http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func formEncode(_ params: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let pairs = params.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }
        return pairs.joined(separator: "&").data(using: .utf8) ?? Data()
    }

    /// ArcGIS reports failures as HTTP 200 with an `error` object in the body.
    private static func throwIfServiceError(_ response: FeatureResponse) throws {
        if let error = response.error {
            let detail = error.details?.joined(separator: " ") ?? ""
            let message = [error.message, detail]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " — ")
            throw ArcGISError.service(message: message.isEmpty ? "Query failed." : message)
        }
    }
}

// MARK: - Wire types

private struct CountResponse: Decodable {
    let count: Int?
}

private struct FeatureResponse: Decodable {
    struct Feature: Decodable {
        let attributes: [String: ArcGISValue]
    }
    struct ServiceError: Decodable {
        let code: Int?
        let message: String?
        let details: [String]?
    }

    let features: [Feature]?
    let error: ServiceError?
    let exceededTransferLimit: Bool?
}
