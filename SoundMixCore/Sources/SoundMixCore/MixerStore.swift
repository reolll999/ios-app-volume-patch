import Foundation

/// 管理多通道独立音量、静音状态、预设切换与本地持久化
public final class MixerStore: ObservableObject {
    @Published public private(set) var states: [AudioChannelKind: ChannelState]
    @Published public private(set) var activePresetID: String?

    private let defaults: UserDefaults
    private let storageKey: String

    public init(
        defaults: UserDefaults = .standard,
        storageKey: String = "com.soundmix.mixer.states.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([AudioChannelKind: ChannelState].self, from: data) {
            var merged = Self.defaultStates()
            for (kind, state) in decoded {
                merged[kind] = ChannelState(
                    volume: Self.clamp(state.volume, for: kind),
                    isMuted: state.isMuted
                )
            }
            self.states = merged
        } else {
            self.states = Self.defaultStates()
        }
    }

    public static func defaultStates() -> [AudioChannelKind: ChannelState] {
        var result: [AudioChannelKind: ChannelState] = [:]
        for kind in AudioChannelKind.allCases {
            result[kind] = ChannelState(volume: kind.defaultVolume, isMuted: false)
        }
        return result
    }

    public static func clamp(_ value: Float, for kind: AudioChannelKind) -> Float {
        min(max(value, 0.0), kind.maxVolume)
    }

    public func state(for kind: AudioChannelKind) -> ChannelState {
        states[kind] ?? ChannelState(volume: kind.defaultVolume, isMuted: false)
    }

    public func effectiveVolume(for kind: AudioChannelKind) -> Float {
        state(for: kind).effectiveVolume
    }

    public func setVolume(_ volume: Float, for kind: AudioChannelKind) {
        var current = state(for: kind)
        current.volume = Self.clamp(volume, for: kind)
        if current.volume > 0 && current.isMuted {
            current.isMuted = false
        }
        states[kind] = current
        activePresetID = nil
        persist()
    }

    public func toggleMute(for kind: AudioChannelKind) {
        var current = state(for: kind)
        current.isMuted.toggle()
        states[kind] = current
        activePresetID = nil
        persist()
    }

    public func setMuted(_ muted: Bool, for kind: AudioChannelKind) {
        var current = state(for: kind)
        current.isMuted = muted
        states[kind] = current
        activePresetID = nil
        persist()
    }

    public func apply(preset: MixerPreset) {
        var updated = states
        for kind in AudioChannelKind.allCases {
            let existing = updated[kind] ?? ChannelState(volume: kind.defaultVolume, isMuted: false)
            let newVolume = preset.volumes[kind].map { Self.clamp($0, for: kind) } ?? existing.volume
            let isMuted = preset.muted.contains(kind)
            updated[kind] = ChannelState(volume: newVolume, isMuted: isMuted)
        }
        states = updated
        activePresetID = preset.id
        persist()
    }

    public func resetDefaults() {
        states = Self.defaultStates()
        activePresetID = nil
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(states) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
