import SoundMixCore
import SwiftUI
import UniformTypeIdentifiers

struct StudyView: View {
    @EnvironmentObject private var mixerStore: MixerStore
    @EnvironmentObject private var audioEngine: SoundMixAudioEngine

    @Binding var showMixerSheet: Bool

    @State private var deck: [VocabWord] = VocabWord.starterDeck
    @State private var currentIndex = 0
    @State private var showMeaning = true
    @State private var autoSpeakOnNext = true
    @State private var showImporter = false
    @State private var importStatusMessage: String?

    private var currentWord: VocabWord? {
        guard deck.indices.contains(currentIndex) else { return nil }
        return deck[currentIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                // 无闪避状态横幅
                HStack(spacing: 8) {
                    Image(systemName: "waveform.badge.plus")
                        .foregroundStyle(.green)
                    Text("无闪避混音已开启：发音时后台音乐不会变小")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(mixerStore.effectiveVolume(for: .studySpeech) * 100))%")
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(.tint)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)

                if let word = currentWord {
                    // 单词卡片
                    VStack(spacing: 14) {
                        HStack {
                            Text("\(currentIndex + 1) / \(deck.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Toggle("切词自动发音", isOn: $autoSpeakOnNext)
                                .labelsHidden()
                            Text("自动发音")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        Text(word.word)
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)

                        if !word.phonetic.isEmpty {
                            Text(word.phonetic)
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 14) {
                            Button {
                                audioEngine.speak(text: word.word, language: "en-US")
                            } label: {
                                Label("美音", systemImage: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                audioEngine.speak(text: word.word, language: "en-GB")
                            } label: {
                                Label("英音", systemImage: "speaker.wave.2")
                            }
                            .buttonStyle(.bordered)
                        }

                        Divider()
                            .padding(.vertical, 4)

                        if showMeaning {
                            VStack(spacing: 10) {
                                Text(word.meaning)
                                    .font(.headline)
                                    .multilineTextAlignment(.center)

                                if !word.example.isEmpty {
                                    Button {
                                        audioEngine.speak(text: word.example, language: "en-US")
                                    } label: {
                                        HStack(alignment: .top, spacing: 6) {
                                            Image(systemName: "play.circle.fill")
                                                .foregroundStyle(.tint)
                                            Text(word.example)
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.leading)
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            Button("点击显示释义与例句") {
                                withAnimation { showMeaning = true }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.tint)
                        }

                        Spacer(minLength: 8)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: 380)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .strokeBorder(Color(.separator).opacity(0.25), lineWidth: 1)
                    )
                    .padding(.horizontal)

                    // 切词控制栏
                    HStack(spacing: 16) {
                        Button {
                            moveCard(by: -1)
                        } label: {
                            Label("上一个", systemImage: "chevron.left")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            withAnimation { showMeaning.toggle() }
                        } label: {
                            Image(systemName: showMeaning ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            moveCard(by: 1)
                        } label: {
                            Label("下一个", systemImage: "chevron.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal)
                }

                if let status = importStatusMessage {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.top, 8)
            .navigationTitle("背单词")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入词表", systemImage: "square.and.arrow.down")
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
                isPresented: $showImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText, .tabSeparatedText],
                allowsMultipleSelection: false
            ) { result in
                handleVocabImport(result)
            }
        }
    }

    private func moveCard(by delta: Int) {
        guard !deck.isEmpty else { return }
        currentIndex = (currentIndex + delta + deck.count) % deck.count
        if autoSpeakOnNext, let word = currentWord {
            audioEngine.speak(text: word.word, language: "en-US")
        }
    }

    private func handleVocabImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let parsed = VocabParser.parse(text)
                if parsed.isEmpty {
                    importStatusMessage = "未解析到有效词条，请使用「单词,释义,音标,例句」CSV/TXT 格式"
                } else {
                    deck = parsed
                    currentIndex = 0
                    importStatusMessage = "已成功导入 \(parsed.count) 个单词"
                }
            } catch {
                importStatusMessage = "读取词表失败: \(error.localizedDescription)"
            }
        case .failure(let error):
            importStatusMessage = "导入取消或失败: \(error.localizedDescription)"
        }
    }
}
