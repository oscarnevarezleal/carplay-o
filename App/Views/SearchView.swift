import DashCore
import MapKit
import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WhileParked(message: "Tap the microphone and say “Navigate to…” instead.") {
                PlacePicker { place in
                    dismiss()
                    Task { await model.navigation.navigate(to: place) }
                }
            }
            .navigationTitle("Where to?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

struct PlacePicker: View {
    @Environment(AppModel.self) private var model
    let onPick: (Place) -> Void

    @State private var query = ""
    @State private var results: [FoundPlace] = []
    @State private var message: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        List {
            TextField("Place or address", text: $query)
                .focused($isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if let message { Text(message).foregroundStyle(.secondary) }
            ForEach(results) { result in
                Button { onPick(result.place) } label: {
                    VStack(alignment: .leading) {
                        Text(result.place.name).font(.headline)
                        Text(result.address).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .onAppear { isFocused = true }
        .task(id: query) { await search() }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            results = []
            message = nil
            return
        }
        // Wait for a pause in typing; a new letter cancels this task.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        do {
            let found = try await PlaceSearch.places(text, near: model.navigation.location?.coordinate)
            guard !Task.isCancelled else { return }
            results = found
            message = found.isEmpty ? "No results." : nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            message = (error as? MKError)?.code == .placemarkNotFound ? "No results." : "Search isn't available. Check your connection."
        }
    }
}

/// Replaces its content while the car is moving, unless a passenger is using it.
struct WhileParked<Content: View>: View {
    @Environment(AppModel.self) private var model
    @State private var isPassenger = false
    let message: String
    @ViewBuilder let content: Content

    var body: some View {
        if model.navigation.isMoving, !isPassenger {
            ContentUnavailableView {
                Label("Locked while driving", systemImage: "steeringwheel")
            } description: {
                Text(message)
            } actions: {
                Button("I'm a passenger") { isPassenger = true }.buttonStyle(.bordered)
            }
        } else {
            content
        }
    }
}
