import DashCore
import SwiftUI

extension WidgetKind {
    var title: String {
        switch self {
        case .trip: "Trip"
        case .music: "Music"
        case .speed: "Speed"
        case .clock: "Clock"
        case .places: "Home and Work"
        case .compass: "Compass"
        }
    }
    var symbol: String {
        switch self {
        case .trip: "flag.checkered"
        case .music: "music.note"
        case .speed: "speedometer"
        case .clock: "clock"
        case .places: "house"
        case .compass: "safari"
        }
    }
}

struct WidgetPanel: View {
    @Environment(AppModel.self) private var model
    private static let spacing: CGFloat = 10

    var body: some View {
        let rows = model.settings.value.widgetRows
        GeometryReader { geometry in
            let count = CGFloat(max(1, rows.count))
            // Rows share the height, and scroll once they'd get too small to tap.
            let height = max(82, (geometry.size.height - Self.spacing * (count - 1)) / count)
            ScrollView {
                VStack(spacing: Self.spacing) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: Self.spacing) {
                            ForEach(row) { WidgetCard(kind: $0.kind) }
                        }
                        .frame(height: height)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }
}

private struct WidgetCard: View {
    let kind: WidgetKind

    var body: some View {
        Group {
            switch kind {
            case .trip: TripWidget()
            case .music: MusicWidget()
            case .speed: SpeedWidget()
            case .clock: ClockWidget()
            case .places: PlacesWidget()
            case .compass: CompassWidget()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The light layer keeps cards visible on dark backgrounds.
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 22))
        .background(.black.opacity(0.4), in: .rect(cornerRadius: 22))
    }
}

private struct TripWidget: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let navigation = model.navigation
        if let destination = navigation.destination {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if let progress = navigation.progress {
                        Text(Date.now.addingTimeInterval(progress.timeRemaining), style: .time)
                            .font(.title.bold().monospacedDigit())
                        Text(summary(progress, metric: navigation.usesMetric)).font(.subheadline).lineLimit(1)
                    } else {
                        Text("…").font(.title.bold())
                    }
                }
                Spacer()
                Button { navigation.stop() } label: {
                    Text("End").font(.headline).frame(width: 64, height: 52)
                        .background(.red, in: .rect(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("End trip")
            }
        } else {
            Button { model.sheet = .search } label: {
                Label("Where to?", systemImage: "magnifyingglass")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private func summary(_ progress: RouteProgress, metric: Bool) -> String {
        let minutes = max(1, Int((progress.timeRemaining / 60).rounded()))
        let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        return "\(time) · \(DistanceText.string(meters: progress.distanceRemaining, metric: metric))"
    }
}

private struct MusicWidget: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let music = model.music
        switch music.access {
        case .notAsked:
            Button { music.connect() } label: {
                Label("Connect Apple Music", systemImage: "music.note")
                    .font(.headline)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        case .denied:
            Text("Allow Media & Apple Music in iPhone Settings to control music.")
                .font(.subheadline)
        case .allowed:
            HStack(spacing: 4) {
                artwork(music.artwork)
                VStack(alignment: .leading) {
                    Text(music.title ?? "Not playing").font(.headline)
                    if let artist = music.artist { Text(artist).font(.subheadline).foregroundStyle(.secondary) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.leading, 6)
                Spacer(minLength: 0)
                control("backward.fill", "Previous") { music.previous() }
                control(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause" : "Play") {
                    if music.isPlaying { music.pause() } else { music.play() }
                }
                control("forward.fill", "Next") { music.next() }
            }
        }
    }

    @ViewBuilder private func artwork(_ image: UIImage?) -> some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.title2).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.12))
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    private func control(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2).frame(width: 44, height: 56).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct SpeedWidget: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let metric = model.navigation.usesMetric
        VStack(spacing: 0) {
            Text(model.navigation.speed.map { String(Int(($0 * (metric ? 3.6 : 2.23694)).rounded())) } ?? "–")
                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                .minimumScaleFactor(0.5)
            Text(metric ? "km/h" : "mph").font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ClockWidget: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 0) {
                Text(context.date, style: .time)
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

private struct PlacesWidget: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            button("Home", "house.fill", model.settings.value.home)
            button("Work", "briefcase.fill", model.settings.value.work)
        }
    }

    private func button(_ name: String, _ symbol: String, _ place: Place?) -> some View {
        Button { model.navigate(to: place, missing: name) } label: {
            Label(name, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 14))
                .opacity(place == nil ? 0.5 : 1)
        }
        .buttonStyle(.plain)
    }
}

private struct CompassWidget: View {
    @Environment(AppModel.self) private var model
    private static let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

    var body: some View {
        // Direction of travel beats the magnetic compass, which a car disturbs.
        let course = model.navigation.location?.course ?? -1
        let degrees = model.navigation.isMoving && course >= 0 ? course : model.navigation.heading
        VStack(spacing: 4) {
            Image(systemName: "location.north.fill")
                .font(.title)
                .rotationEffect(.degrees(-(degrees ?? 0)))
            Text(degrees.map { Self.names[Int(($0 / 45).rounded()) % 8] } ?? "–").font(.title2.bold())
        }
        .accessibilityElement(children: .combine)
    }
}
