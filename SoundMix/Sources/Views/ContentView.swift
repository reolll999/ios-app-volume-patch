import SoundMixCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var mixerStore: MixerStore
    @EnvironmentObject private var audioEngine: SoundMixAudioEngine

    @State private var selectedTab: AppTab = .study
    @State private var showMixerSheet = false

    enum AppTab: Hashable {
        case study
        case music
        case web
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView(selection: $selectedTab) {
                StudyView(showMixerSheet: $showMixerSheet)
                    .tabItem {
                        Label("背单词", systemImage: "book.fill")
                    }
                    .tag(AppTab.study)

                MusicView(showMixerSheet: $showMixerSheet)
                    .tabItem {
                        Label("音乐", systemImage: "music.note.list")
                    }
                    .tag(AppTab.music)

                WebStudyView(showMixerSheet: $showMixerSheet)
                    .tabItem {
                        Label("网页学习", systemImage: "globe")
                    }
                    .tag(AppTab.web)
            }

            // 全局快捷调音台悬浮入口
            Button {
                showMixerSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                    Text("调音台")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
            }
            .padding(.trailing, 16)
            .padding(.bottom, 64)
            .accessibilityLabel("打开多通道调音台")
        }
        .sheet(isPresented: $showMixerSheet) {
            MixerSheetView()
                .environmentObject(mixerStore)
                .environmentObject(audioEngine)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert("音频提示", isPresented: Binding(
            get: { audioEngine.lastErrorMessage != nil },
            set: { if !$0 { audioEngine.lastErrorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) {
                audioEngine.lastErrorMessage = nil
            }
        } message: {
            Text(audioEngine.lastErrorMessage ?? "")
        }
    }
}
