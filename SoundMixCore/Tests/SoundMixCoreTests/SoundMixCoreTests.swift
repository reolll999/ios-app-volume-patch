import Foundation
import Testing
@testable import SoundMixCore

struct SoundMixCoreTests {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "SoundMixCoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    @Test("音量边界钳位与持久化读写")
    func volumeClampingAndPersistence() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = MixerStore(defaults: defaults, storageKey: "test_key")

        // 音乐通道允许最高 1.5 倍增益
        store.setVolume(2.0, for: .music)
        #expect(abs(store.effectiveVolume(for: .music) - 1.5) < 0.0001)

        // 背单词通道上限 1.0
        store.setVolume(1.8, for: .studySpeech)
        #expect(abs(store.effectiveVolume(for: .studySpeech) - 1.0) < 0.0001)

        // 负值钳位到 0.0
        store.setVolume(-0.5, for: .ambient)
        #expect(abs(store.effectiveVolume(for: .ambient) - 0.0) < 0.0001)

        // 重新加载后状态保持一致
        let reloaded = MixerStore(defaults: defaults, storageKey: "test_key")
        #expect(abs(reloaded.effectiveVolume(for: .music) - 1.5) < 0.0001)
        #expect(abs(reloaded.effectiveVolume(for: .studySpeech) - 1.0) < 0.0001)
    }

    @Test("静音与取消静音保留原音量值")
    func mutePreservesUnderlyingVolume() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = MixerStore(defaults: defaults, storageKey: "mute_key")
        store.setVolume(0.65, for: .music)
        store.toggleMute(for: .music)

        #expect(store.state(for: .music).isMuted)
        #expect(abs(store.effectiveVolume(for: .music) - 0.0) < 0.0001)
        #expect(abs(store.state(for: .music).volume - 0.65) < 0.0001)

        store.toggleMute(for: .music)
        #expect(!store.state(for: .music).isMuted)
        #expect(abs(store.effectiveVolume(for: .music) - 0.65) < 0.0001)
    }

    @Test("一键应用外部音乐兼容预设")
    func applyBuiltInPreset() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = MixerStore(defaults: defaults, storageKey: "preset_key")
        let externalPreset = MixerPreset.builtInPresets.first { $0.id == "external_music" }!

        store.apply(preset: externalPreset)
        #expect(store.activePresetID == "external_music")
        #expect(store.state(for: .music).isMuted)
        #expect(abs(store.effectiveVolume(for: .music) - 0.0) < 0.0001)
        #expect(abs(store.effectiveVolume(for: .studySpeech) - 0.85) < 0.0001)
    }

    @Test("CSV 与 TSV 词表解析")
    func vocabParserCSVAndTSV() {
        let csv = """
        word,meaning,phonetic,example
        # comment line
        serendipity,机缘巧合,/ˌser.ənˈdɪp.ə.ti/,"It was pure, unexpected serendipity."
        pragmatic\t务实的\t/præɡˈmæt.ɪk/\tA pragmatic plan.
        invalid_single_column_line
        """

        let words = VocabParser.parse(csv)
        #expect(words.count == 2)
        #expect(words[0].word == "serendipity")
        #expect(words[0].meaning == "机缘巧合")
        #expect(words[0].example == "It was pure, unexpected serendipity.")
        #expect(words[1].word == "pragmatic")
        #expect(words[1].meaning == "务实的")
    }
}
