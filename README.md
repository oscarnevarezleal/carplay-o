# DashO

A driving dashboard for an iPhone mounted in the car: map and turn-by-turn
directions, Apple Music controls, voice commands, rearrangeable widgets and
backgrounds you choose. It runs on the iPhone's own screen. It is not an Apple
CarPlay app and doesn't appear on the car's display.

## Run it

Needs Xcode 26 or later and an iPhone on iOS 18 or later.

1. Open `DashO.xcodeproj`.
2. Select the **DashO** target, then **Signing & Capabilities**. Choose your
   team and change the bundle identifier from `com.example.DashO` to your own.
3. Pick your iPhone and press Run.

It also runs in the simulator, with a stand-in track instead of real music. To
simulate a drive, use **Features > Location > Freeway Drive**.

## Voice commands (English)

Tap the microphone, then say one of these:

- "Navigate to the airport", "Take me home", "Go to work"
- "What's my ETA?", "Stop navigation", "Mute directions"
- "Play", "Pause", "Next song", "Previous song"

## Code

| Folder | Contents |
|---|---|
| `DashCore` | Route tracking, spoken prompts, voice commands, saved settings. No Apple frameworks, so `swift test --package-path DashCore` also runs on Linux. |
| `App/Models` | Location, directions, music, speech |
| `App/Views` | Dashboard, map, widgets, search, settings |

To add a widget, add a case to `WidgetKind` in `DashCore`, put it in
`DashSettings.defaultWidgets`, and give it a view in `App/Views/Widgets.swift`.

GitHub Actions builds the app on every push and saves simulator screenshots.
