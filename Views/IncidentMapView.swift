//
//  IncidentMapView.swift
//  atl-crime-dash
//
//  Interactive MapKit view driven by the Longitude/Latitude columns.
//

import SwiftUI
import MapKit

struct IncidentMapView: View {
    let incidents: [CrimeIncident]
    let pinLimit: Int

    @State private var camera: MapCameraPosition = .region(Self.atlantaRegion)
    @State private var selected: CrimeIncident?

    private static let atlantaRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 33.7628, longitude: -84.4220),
        span: MKCoordinateSpan(latitudeDelta: 0.34, longitudeDelta: 0.34)
    )

    var body: some View {
        DashboardCard(title: "Incident Map", subtitle: subtitle) {
            if incidents.isEmpty {
                EmptyChartState(message: "No mappable incidents match these filters.")
            } else {
                Map(position: $camera, selection: $selected) {
                    ForEach(incidents) { incident in
                        if let coordinate = incident.coordinate {
                            Marker(
                                incident.nibrsOffense ?? "Incident",
                                systemImage: incident.involvesFirearm
                                    ? "scope" : "mappin",
                                coordinate: coordinate
                            )
                            .tint(incident.involvesFirearm ? .red : .blue)
                            .tag(incident)
                        }
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                    #if !os(macOS)
                    MapUserLocationButton()
                    #endif
                }
                .frame(height: 420)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .safeAreaInset(edge: .bottom) {
                    if let selected {
                        IncidentCallout(incident: selected)
                            .padding(10)
                    }
                }

                HStack(spacing: 16) {
                    LegendDot(color: .red, label: "Firearm involved")
                    LegendDot(color: .blue, label: "No firearm")
                    Spacer()
                    Button("Recenter", systemImage: "location") {
                        withAnimation { camera = .region(Self.atlantaRegion) }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                }
                .font(.caption)
            }
        }
    }

    private var subtitle: String {
        let base = "\(incidents.count.formatted()) geocoded incidents"
        // The layer caps a single query at 2,000 rows, so dense filters are truncated.
        return incidents.count >= pinLimit
            ? base + " (most recent \(pinLimit.formatted()) shown)"
            : base
    }
}

private struct IncidentCallout: View {
    let incident: CrimeIncident

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(incident.nibrsOffense ?? "Incident")
                .font(.subheadline.bold())
            if let address = incident.streetAddress {
                Text(address).font(.caption)
            }
            HStack(spacing: 8) {
                if let date = incident.reportDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
                if let hood = incident.neighborhood {
                    Text("· \(hood)")
                }
                if incident.involvesFirearm {
                    Text("· Firearm").foregroundStyle(.red)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct LegendDot: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundStyle(.secondary)
        }
    }
}
