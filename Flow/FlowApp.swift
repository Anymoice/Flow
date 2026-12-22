import SwiftUI
import TipKit
import CoreSpotlight

@main
struct FlowApp: App {
    @StateObject private var store = FlowStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(FlowTheme.accent)
                .preferredColorScheme(store.preferredColorScheme)
                .task {
                    try? Tips.configure([
                        .displayFrequency(.immediate)
                    ])
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    store.handleSpotlightContinuation(activity)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        store.handleSceneBecameActive()
                    } else if newPhase == .background {
                        store.saveToDisk()
                    }
                }
        }
    }
}
