import DashCore
import MapKit
import SwiftUI

struct MapPanel: View {
    @Environment(AppModel.self) private var model
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var isFollowing = true

    private var navigation: NavigationModel { model.navigation }

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            if let route = navigation.route {
                MapPolyline(coordinates: route.path.map(\.clLocation))
                    .stroke(.blue, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
            if let destination = navigation.destination {
                Marker(destination.name, coordinate: destination.coordinate.clLocation)
            }
        }
        .mapStyle(model.settings.value.mapLook == .satellite
                  ? .hybrid(elevation: .flat, showsTraffic: true)
                  : .standard(elevation: .flat, pointsOfInterest: .excludingAll, showsTraffic: true))
        .mapControlVisibility(.hidden)
        .environment(\.colorScheme, model.settings.value.mapLook == .light ? .light : .dark)
        .clipShape(.rect(cornerRadius: 22))
        .overlay(alignment: .top) { ManeuverBanner().padding(10) }
        .overlay(alignment: .bottomTrailing) {
            if !isFollowing {
                Button { isFollowing = true; follow() } label: {
                    Image(systemName: "location.fill")
                        .font(.title2)
                        .frame(width: 56, height: 56)
                        .background(.blue, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Center on my location")
                .padding(14)
            }
        }
        .onChange(of: camera.positionedByUser) { _, byUser in
            if byUser { isFollowing = false }
        }
        .onChange(of: navigation.location) { follow() }
        .onChange(of: navigation.isNavigating) { isFollowing = true; follow() }
    }

    private func follow() {
        guard isFollowing, let location = navigation.location else { return }
        let bearing: Double
        if location.course >= 0, (navigation.speed ?? 0) > 1 {
            bearing = location.course
        } else {
            bearing = navigation.progress?.roadBearing ?? 0
        }
        let next = MapCamera(
            centerCoordinate: location.coordinate,
            distance: navigation.isNavigating ? 700 : 2000,
            heading: navigation.isNavigating ? bearing : 0,
            pitch: navigation.isNavigating ? 50 : 0)
        withAnimation(.linear(duration: 0.9)) { camera = .camera(next) }
    }
}

private struct ManeuverBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let navigation = model.navigation
        if navigation.isLocationDenied {
            notice("Location is off for DashO. Turn it on in iPhone Settings.", "location.slash.fill")
        } else if navigation.isRouting {
            notice(navigation.route == nil ? "Finding a route…" : "Finding a new route…", "arrow.triangle.turn.up.right.diamond")
        } else if let message = navigation.errorMessage {
            Button { Task { await navigation.retry() } } label: {
                notice("\(message) Tap to retry.", "exclamationmark.triangle.fill")
            }
            .buttonStyle(.plain)
        } else if let maneuver = navigation.nextManeuver, let distance = navigation.progress?.distanceToManeuver {
            HStack(spacing: 14) {
                Image(systemName: ManeuverSymbol.name(for: maneuver.instruction))
                    .font(.system(size: 38, weight: .bold))
                    .frame(width: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(DistanceText.string(meters: distance, metric: navigation.usesMetric))
                        .font(.title.bold().monospacedDigit())
                    Text(maneuver.instruction)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Color(red: 0.03, green: 0.35, blue: 0.2).opacity(0.95), in: .rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)
        }
    }

    private func notice(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.headline)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.8), in: .rect(cornerRadius: 16))
    }
}
