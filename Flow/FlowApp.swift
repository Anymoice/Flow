import SwiftUI
import TipKit
import CoreSpotlight

@main
struct FlowApp: App {
    @State private var store: FlowStore = FlowStore()
    @State private var biometricLock: BiometricLockService = BiometricLockService.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(biometricLock)
                .tint(FlowTheme.accent)
                .preferredColorScheme(store.preferredColorScheme)
                .task {
                    try? Tips.configure([
                        .displayFrequency(.immediate)
                    ])
                    if store.preferences.biometricLockEnabled {
                        biometricLock.lockIfNeeded(enabled: true)
                        _ = await biometricLock.unlock()
                    }
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    store.handleSpotlightContinuation(activity)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        store.handleSceneBecameActive()
                        if store.preferences.biometricLockEnabled && biometricLock.isLocked {
                            Task { _ = await biometricLock.unlock() }
                        }
                    case .background:
                        store.handleSceneEnteredBackground()
                        if store.preferences.biometricLockEnabled {
                            biometricLock.lockIfNeeded(enabled: true)
                        }
                    default:
                        break
                    }
                }
        }
    }
}
