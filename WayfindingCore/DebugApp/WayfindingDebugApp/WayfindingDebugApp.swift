// WayfindingDebugApp.swift — DebugApp entry point.
// SwiftUI iOS app, dark theme, monospaced font.
// Demonstrates the full Layer 1 → 2 → 2.5 → 3 → 4a spine on a real iPhone.

import SwiftUI

@main
struct WayfindingDebugApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}
