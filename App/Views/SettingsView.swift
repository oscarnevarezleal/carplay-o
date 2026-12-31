import DashCore
import PhotosUI
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var photoFailed = false

    var body: some View {
        @Bindable var store = model.settings
        NavigationStack {
            WhileParked(message: "Change your dashboard when you're parked.") {
                List {
                    Section("Background") {
                        backgrounds
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("Choose a photo", systemImage: "photo")
                        }
                        if photoFailed { Text("That photo couldn't be opened.").foregroundStyle(.red) }
                        LabeledContent("Darken") { Slider(value: $store.value.dimming, in: 0...0.8) }
                    }
                    Section("Map") {
                        Picker("Style", selection: $store.value.mapLook) {
                            Text("Dark").tag(MapLook.dark)
                            Text("Light").tag(MapLook.light)
                            Text("Satellite").tag(MapLook.satellite)
                        }
                        Toggle("Map on the right", isOn: $store.value.mapOnRight)
                    }
                    Section("Places") {
                        placeLink("Home", place: $store.value.home)
                        placeLink("Work", place: $store.value.work)
                    }
                    Section {
                        ForEach($store.value.widgets) { $item in
                            HStack {
                                Label(item.kind.title, systemImage: item.kind.symbol)
                                Spacer()
                                Picker("Size", selection: $item.isWide) {
                                    Text("Small").tag(false)
                                    Text("Wide").tag(true)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 150)
                                .disabled(!item.isVisible)
                                Toggle(item.kind.title, isOn: $item.isVisible).labelsHidden()
                            }
                        }
                        .onMove { store.value.widgets.move(fromOffsets: $0, toOffset: $1) }
                    } header: {
                        Text("Widgets")
                    } footer: {
                        Text("Touch and hold a widget, then drag to reorder.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    try store.setPhoto(data)
                    photoFailed = false
                } catch {
                    photoFailed = true
                }
                photoItem = nil
            }
        }
    }

    private var backgrounds: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(BackgroundPreset.all) { preset in
                    swatch(preset.name, .preset(preset.id)) { preset.gradient }
                }
                if let photo = model.settings.photo {
                    swatch("Photo", .photo) { Image(uiImage: photo).resizable().scaledToFill() }
                }
            }
            .padding(4)
        }
        .scrollIndicators(.hidden)
    }

    private func swatch<Fill: View>(
        _ name: String, _ background: Background, @ViewBuilder fill: () -> Fill
    ) -> some View {
        let isSelected = model.settings.value.background == background
        return Button { model.settings.value.background = background } label: {
            VStack(spacing: 6) {
                fill()
                    .frame(width: 96, height: 54)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(isSelected ? Color.blue : .white.opacity(0.2), lineWidth: isSelected ? 3 : 1)
                    }
                Text(name).font(.caption)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func placeLink(_ title: String, place: Binding<Place?>) -> some View {
        NavigationLink {
            ChoosePlaceView(title: title, place: place)
        } label: {
            LabeledContent(title, value: place.wrappedValue?.name ?? "Not set")
        }
        .swipeActions {
            if place.wrappedValue != nil {
                Button("Remove", role: .destructive) { place.wrappedValue = nil }
            }
        }
    }
}

private struct ChoosePlaceView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @Binding var place: Place?

    var body: some View {
        WhileParked(message: "Set this when you're parked.") {
            PlacePicker {
                place = $0
                dismiss()
            }
        }
        .navigationTitle(title)
    }
}
