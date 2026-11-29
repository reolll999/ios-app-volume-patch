import SoundMixCore
import SwiftUI
import UniformTypeIdentifiers

struct MusicView: View {
    @EnvironmentObject private var mixerStore: MixerStore
    @EnvironmentObject private var audioEngine: SoundMixAudioEngine

    @Binding var showMixerSheet: Bool

    @State private var showMusicImporter = false
    @State private var showAmbientImporter = false

    var body: some View {
        NavigationStack {
            List {
                // 当前播放控制区
                Section {
                    VStack(spacing: 12) {
                        HStack {
                            Image(systemName: "music.note")
                                .font(.title2)
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentTrackTitle)
                                    .font(.headline)
                                    .lineLimit(1)
                                Text("独立音量: \(Int(mixerStore.effectiveVolume(for: .music) * 100))%（支持锁屏后台播放）")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        HStack(spacing: 24) {
                            Button {
                                audioEngine.previousTrack()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.title3)
                            }
                            .disabled(audioEngine.musicPlaylist.isEmpty)

                            Button {
                                audioEngine.toggleMusicPlayPause()
                            } label: {
                                Image(systemName: audioEngine.isMusicPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 44))
                            }
                            .disabled(audioEngine.musicPlaylist.isEmpty)

                            Button {
                                audioEngine.nextTrack()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.title3)
                            }
                            .disabled(audioEngine.musicPlaylist.isEmpty)

                            Spacer()

                            Button {
                                audioEngine.isMusicLooping.toggle()
                            } label: {
                                Image(systemName: audioEngine.isMusicLooping ? "repeat.1" : "repeat")
                                    .foregroundStyle(audioEngine.isMusicLooping ? Color.accentColor : Color.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("背景音乐通道（AudioKit）")
                }

                // 本地歌单
                Section {
                    if audioEngine.musicPlaylist.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("暂未导入本地音乐")
                                .font(.subheadline.weight(.medium))
                            Text("点击右上角 + 从 iPhone「文件」导入 MP3 / M4A / WAV / FLAC；如果你习惯用网易云或 Apple Music 在后台放歌，也可以直接外部播放，本 App 同样不会压低它们的音量。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else {
                        ForEach(Array(audioEngine.musicPlaylist.enumerated()), id: \.element.id) { index, track in
                            Button {
                                audioEngine.playMusic(at: index)
                            } label: {
                                HStack {
                                    Image(systemName: audioEngine.currentMusicIndex == index && audioEngine.isMusicPlaying ? "waveform" : "music.note")
                                        .foregroundStyle(audioEngine.currentMusicIndex == index ? Color.accentColor : Color.secondary)
                                    Text(track.title)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                        }
                        .onDelete { offsets in
                            audioEngine.removeMusic(at: offsets)
                        }
                    }
                } header: {
                    Text("歌单（\(audioEngine.musicPlaylist.count)）")
                }

                // 第二独立通道：环境白噪音 / 辅助音轨
                Section {
                    HStack {
                        Image(systemName: "cloud.rain.fill")
                            .foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(audioEngine.ambientTrack?.title ?? "未设置环境音 / 白噪音")
                                .font(.subheadline)
                            Text("可与背景音乐和背单词同时混音播放，独立调节音量")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if audioEngine.ambientTrack != nil {
                            Button {
                                audioEngine.toggleAmbientPlayPause()
                            } label: {
                                Image(systemName: audioEngine.isAmbientPlaying ? "pause.fill" : "play.fill")
                            }
                            .buttonStyle(.bordered)
                        }
                        Button("导入") {
                            showAmbientImporter = true
                        }
                        .buttonStyle(.bordered)
                    }
                } header: {
                    Text("环境白噪音通道（第 2 独立音轨）")
                }
            }
            .navigationTitle("音乐与混音")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showMusicImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showMixerSheet = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .fileImporter(
                isPresented: $showMusicImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    audioEngine.importMusicFiles(from: urls)
                }
            }
            .fileImporter(
                isPresented: $showAmbientImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls), let first = urls.first {
                    audioEngine.importAmbientFile(from: first)
                }
            }
        }
    }

    private var currentTrackTitle: String {
        guard let idx = audioEngine.currentMusicIndex,
              audioEngine.musicPlaylist.indices.contains(idx) else {
            return "未播放"
        }
        return audioEngine.musicPlaylist[idx].title
    }
}
