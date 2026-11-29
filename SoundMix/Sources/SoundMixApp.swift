import SoundMixCore
import SwiftUI

@main
struct SoundMixApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var mixerStore: MixerStore
    @StateObject private var audioEngine: SoundMixAudioEngine

    init() {
        let store = MixerStore()
        _mixerStore = StateObject(wrappedValue: store)
        _audioEngine = StateObject(wrappedValue: SoundMixAudioEngine(mixerStore: store))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(mixerStore)
                .environmentObject(audioEngine)
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        AudioSessionManager.shared.configureNoDuckingSession()
                    }
                }
        }
    }
}
