import DashCore
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        GeometryReader { geometry in
            HStack(spacing: 10) {
                Dock()
                if model.settings.value.mapOnRight {
                    WidgetPanel().frame(width: panelWidth(geometry.size.width))
                    MapPanel()
                } else {
                    MapPanel()
                    WidgetPanel().frame(width: panelWidth(geometry.size.width))
                }
            }
        }
        .padding(.vertical, 10)
        .background { DashBackground().ignoresSafeArea() }
        .overlay(alignment: .top) { VoiceBanner() }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .search: SearchView()
            case .settings: SettingsView()
            }
        }
    }

    private func panelWidth(_ total: CGFloat) -> CGFloat { min(400, total * 0.42) }
}

struct DashBackground: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let settings = model.settings.value
        ZStack {
            if settings.background == .photo, let photo = model.settings.photo {
                // The overlay keeps a filled photo from widening the layout.
                Color.black.overlay { Image(uiImage: photo).resizable().scaledToFill() }.clipped()
            } else if case .preset(let id) = settings.background {
                BackgroundPreset.named(id).gradient
            } else {
                BackgroundPreset.all[0].gradient
            }
            Color.black.opacity(settings.dimming)
        }
    }
}

private struct Dock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            button(model.voice.isListening ? "waveform" : "mic.fill", "Voice",
                   tint: model.voice.isListening ? .red : .blue) { model.toggleVoice() }
            button("magnifyingglass", "Search") { model.sheet = .search }
            button(model.settings.value.guidanceMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                   model.settings.value.guidanceMuted ? "Unmute directions" : "Mute directions") {
                model.setMuted(!model.settings.value.guidanceMuted)
            }
            button("gearshape.fill", "Settings") { model.sheet = .settings }
        }
        .frame(width: 64)
    }

    private func button(
        _ symbol: String, _ label: String, tint: Color = .white.opacity(0.14), action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tint, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct VoiceBanner: View {
    @Environment(AppModel.self) private var model

    private var text: String? {
        guard model.voice.isListening else { return model.voice.message }
        return model.voice.transcript.isEmpty ? "Listening…" : model.voice.transcript
    }

    var body: some View {
        if let text {
            Label(text, systemImage: model.voice.isListening ? "waveform" : "bubble.left.fill")
                .font(.title3.weight(.semibold))
                .lineLimit(2)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: .capsule)
                .padding(.top, 14)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
