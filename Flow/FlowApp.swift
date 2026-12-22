import SwiftUI

@main
struct FlowApp: App {
    @StateObject private var store = FlowStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(FlowTheme.accent)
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
