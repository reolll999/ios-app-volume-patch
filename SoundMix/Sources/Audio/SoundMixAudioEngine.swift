import AVFoundation
import AudioKit
import Combine
import Foundation
import MediaPlayer
import SoundMixCore

/// 本地音频曲目模型
public struct AudioTrackItem: Identifiable, Codable, Equatable {
    public let id: UUID
    public let title: String
    public let fileName: String

    public init(id: UUID = UUID(), title: String, fileName: String) {
        self.id = id
        self.title = title
        self.fileName = fileName
    }

    public var fileURL: URL {
        SoundMixAudioEngine.audioDirectory.appendingPathComponent(fileName)
    }
}

/// 基于 AudioKit 5 组装的多通道独立调音引擎：
/// - 音乐通道（AudioKit AudioPlayer）
/// - 环境白噪音通道（AudioKit AudioPlayer）
/// - 主混音输出（AudioKit Mixer）
/// - 背单词发音通道（AVSpeechSynthesizer，共享无闪避 AudioSession）
@MainActor
public final class SoundMixAudioEngine: NSObject, ObservableObject {
    public let mixerStore: MixerStore

    // AudioKit 5 核心节点（不重复造底层音频引擎轮子）
    private let engine = AudioEngine()
    private let musicPlayer = AudioPlayer()
    private let ambientPlayer = AudioPlayer()
    private let masterMixer: Mixer

    // 单词朗读引擎
    private let speechSynthesizer = AVSpeechSynthesizer()

    // 播放状态
    @Published public private(set) var musicPlaylist: [AudioTrackItem] = []
    @Published public private(set) var currentMusicIndex: Int?
    @Published public private(set) var isMusicPlaying = false
    @Published public var isMusicLooping = false {
        didSet {
            musicPlayer.isLooping = isMusicLooping
        }
    }

    @Published public private(set) var ambientTrack: AudioTrackItem?
    @Published public private(set) var isAmbientPlaying = false
    @Published public var lastErrorMessage: String?

    private var cancellables = Set<AnyCancellable>()
    private let playlistStorageKey = "com.soundmix.music.playlist.v1"
    private let ambientStorageKey = "com.soundmix.ambient.track.v1"

    public static var audioDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ImportedAudio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public init(mixerStore: MixerStore = MixerStore()) {
        self.mixerStore = mixerStore
        self.masterMixer = Mixer(musicPlayer, ambientPlayer)
        super.init()

        AudioSessionManager.shared.configureNoDuckingSession()
        configureAudioKitGraph()
        loadPersistedTracks()
        bindMixerStore()
        setupRemoteCommandCenter()
    }

    private func configureAudioKitGraph() {
        ambientPlayer.isLooping = true
        musicPlayer.completionHandler = { [weak self] in
            Task { @MainActor in
                self?.handleMusicTrackFinished()
            }
        }

        engine.output = masterMixer
        applyAllVolumes()
        startEngineIfNeeded()
    }

    private func startEngineIfNeeded() {
        AudioSessionManager.shared.configureNoDuckingSession()
        if !engine.avEngine.isRunning {
            do {
                try engine.start()
            } catch {
                lastErrorMessage = "音频引擎启动失败: \(error.localizedDescription)"
            }
        }
    }

    private func bindMixerStore() {
        mixerStore.$states
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyAllVolumes()
            }
            .store(in: &cancellables)
    }

    private func applyAllVolumes() {
        musicPlayer.volume = mixerStore.effectiveVolume(for: .music)
        ambientPlayer.volume = mixerStore.effectiveVolume(for: .ambient)
        masterMixer.volume = mixerStore.effectiveVolume(for: .master)
    }

    // MARK: - 本地音频导入

    public func importMusicFiles(from urls: [URL]) {
        for url in urls {
            guard let item = copySecurityScopedAudio(from: url) else { continue }
            musicPlaylist.append(item)
        }
        savePlaylist()
        if currentMusicIndex == nil, !musicPlaylist.isEmpty {
            playMusic(at: 0)
        }
    }

    public func importAmbientFile(from url: URL) {
        guard let item = copySecurityScopedAudio(from: url) else { return }
        ambientTrack = item
        if let data = try? JSONEncoder().encode(item) {
            UserDefaults.standard.set(data, forKey: ambientStorageKey)
        }
        playAmbient()
    }

    private func copySecurityScopedAudio(from sourceURL: URL) -> AudioTrackItem? {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let ext = sourceURL.pathExtension.isEmpty ? "mp3" : sourceURL.pathExtension
        let uniqueName = "\(UUID().uuidString).\(ext)"
        let destinationURL = Self.audioDirectory.appendingPathComponent(uniqueName)

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            let title = sourceURL.deletingPathExtension().lastPathComponent
            return AudioTrackItem(title: title, fileName: uniqueName)
        } catch {
            lastErrorMessage = "导入音频失败: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - 音乐通道控制

    public func playMusic(at index: Int) {
        guard musicPlaylist.indices.contains(index) else { return }
        let track = musicPlaylist[index]
        startEngineIfNeeded()

        do {
            musicPlayer.stop()
            try musicPlayer.load(url: track.fileURL)
            musicPlayer.isLooping = isMusicLooping
            musicPlayer.volume = mixerStore.effectiveVolume(for: .music)
            musicPlayer.play()
            currentMusicIndex = index
            isMusicPlaying = true
            updateNowPlayingInfo(title: track.title)
        } catch {
            lastErrorMessage = "播放失败(\(track.title)): \(error.localizedDescription)"
            isMusicPlaying = false
        }
    }

    public func toggleMusicPlayPause() {
        if isMusicPlaying {
            musicPlayer.pause()
            isMusicPlaying = false
        } else {
            startEngineIfNeeded()
            if currentMusicIndex == nil {
                guard !musicPlaylist.isEmpty else { return }
                playMusic(at: 0)
            } else {
                musicPlayer.resume()
                isMusicPlaying = true
            }
        }
    }

    public func nextTrack() {
        guard !musicPlaylist.isEmpty else { return }
        let next = ((currentMusicIndex ?? -1) + 1) % musicPlaylist.count
        playMusic(at: next)
    }

    public func previousTrack() {
        guard !musicPlaylist.isEmpty else { return }
        let prev = ((currentMusicIndex ?? 0) - 1 + musicPlaylist.count) % musicPlaylist.count
        playMusic(at: prev)
    }

    public func removeMusic(at offsets: IndexSet) {
        for index in offsets {
            let item = musicPlaylist[index]
            try? FileManager.default.removeItem(at: item.fileURL)
            if currentMusicIndex == index {
                musicPlayer.stop()
                isMusicPlaying = false
                currentMusicIndex = nil
            }
        }
        musicPlaylist.remove(atOffsets: offsets)
        savePlaylist()
    }

    private func handleMusicTrackFinished() {
        guard isMusicPlaying, !isMusicLooping else { return }
        if musicPlaylist.count > 1 {
            nextTrack()
        } else {
            isMusicPlaying = false
        }
    }

    // MARK: - 环境白噪音通道控制

    public func playAmbient() {
        guard let track = ambientTrack else { return }
        startEngineIfNeeded()
        do {
            ambientPlayer.stop()
            try ambientPlayer.load(url: track.fileURL)
            ambientPlayer.isLooping = true
            ambientPlayer.volume = mixerStore.effectiveVolume(for: .ambient)
            ambientPlayer.play()
            isAmbientPlaying = true
        } catch {
            lastErrorMessage = "白噪音播放失败: \(error.localizedDescription)"
            isAmbientPlaying = false
        }
    }

    public func toggleAmbientPlayPause() {
        if isAmbientPlaying {
            ambientPlayer.pause()
            isAmbientPlaying = false
        } else {
            playAmbient()
        }
    }

    // MARK: - 背单词无闪避朗读

    public func speak(text: String, language: String = "en-US", rate: Float = AVSpeechUtteranceDefaultSpeechRate) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // 每次朗读前确认会话仍处于无闪避状态
        AudioSessionManager.shared.configureNoDuckingSession()

        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        utterance.rate = rate
        // 独立绑定背单词通道音量 * 主输出增益（AVSpeechUtterance 上限 1.0）
        let studyVol = mixerStore.effectiveVolume(for: .studySpeech)
        let masterVol = min(mixerStore.effectiveVolume(for: .master), 1.0)
        utterance.volume = min(max(studyVol * masterVol, 0.0), 1.0)

        speechSynthesizer.speak(utterance)
    }

    // MARK: - 持久化与锁屏控制

    private func loadPersistedTracks() {
        if let data = UserDefaults.standard.data(forKey: playlistStorageKey),
           let decoded = try? JSONDecoder().decode([AudioTrackItem].self, from: data) {
            musicPlaylist = decoded.filter { FileManager.default.fileExists(atPath: $0.fileURL.path) }
        }
        if let data = UserDefaults.standard.data(forKey: ambientStorageKey),
           let decoded = try? JSONDecoder().decode(AudioTrackItem.self, from: data),
           FileManager.default.fileExists(atPath: decoded.fileURL.path) {
            ambientTrack = decoded
        }
    }

    private func savePlaylist() {
        if let data = try? JSONEncoder().encode(musicPlaylist) {
            UserDefaults.standard.set(data, forKey: playlistStorageKey)
        }
    }

    private func setupRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isMusicPlaying == false {
                    self?.toggleMusicPlayPause()
                }
            }
            return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isMusicPlaying == true {
                    self?.toggleMusicPlayPause()
                }
            }
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.nextTrack()
            }
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.previousTrack()
            }
            return .success
        }
    }

    private func updateNowPlayingInfo(title: String) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "SoundMix 背景音乐"
        ]
        info[MPNowPlayingInfoPropertyPlaybackRate] = isMusicPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
