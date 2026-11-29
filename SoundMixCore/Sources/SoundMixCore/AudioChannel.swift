import Foundation

/// 独立音频通道类型
public enum AudioChannelKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case music
    case studySpeech
    case ambient
    case master

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .music:
            return "背景音乐"
        case .studySpeech:
            return "背单词发音"
        case .ambient:
            return "环境白噪音"
        case .master:
            return "主输出增益"
        }
    }

    public var systemImage: String {
        switch self {
        case .music:
            return "music.note"
        case .studySpeech:
            return "book.fill"
        case .ambient:
            return "cloud.rain.fill"
        case .master:
            return "slider.horizontal.3"
        }
    }

    /// 最大允许音量（AudioKit 支持 > 1.0 增益放大；AVSpeechSynthesizer 上限为 1.0）
    public var maxVolume: Float {
        switch self {
        case .studySpeech:
            return 1.0
        case .music, .ambient, .master:
            return 1.5
        }
    }

    public var defaultVolume: Float {
        switch self {
        case .music:
            return 0.35
        case .studySpeech:
            return 1.0
        case .ambient:
            return 0.25
        case .master:
            return 1.0
        }
    }
}

/// 单个通道的实时状态
public struct ChannelState: Codable, Equatable, Sendable {
    public var volume: Float
    public var isMuted: Bool

    public init(volume: Float, isMuted: Bool = false) {
        self.volume = volume
        self.isMuted = isMuted
    }

    /// 实际输出到音频节点的有效音量（静音时返回 0）
    public var effectiveVolume: Float {
        isMuted ? 0.0 : volume
    }
}

/// 一键场景预设
public struct MixerPreset: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let systemImage: String
    public let volumes: [AudioChannelKind: Float]
    public let muted: Set<AudioChannelKind>

    public init(
        id: String,
        name: String,
        subtitle: String,
        systemImage: String,
        volumes: [AudioChannelKind: Float],
        muted: Set<AudioChannelKind> = []
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.volumes = volumes
        self.muted = muted
    }

    public static let builtInPresets: [MixerPreset] = [
        MixerPreset(
            id: "study_music",
            name: "背单词 + 轻音乐",
            subtitle: "音乐 30% · 单词 100%",
            systemImage: "headphones",
            volumes: [
                .music: 0.30,
                .studySpeech: 1.0,
                .ambient: 0.15,
                .master: 1.0
            ]
        ),
        MixerPreset(
            id: "external_music",
            name: "外部音乐兼容",
            subtitle: "静音内置音乐 · 仅调单词音量",
            systemImage: "music.note.list",
            volumes: [
                .music: 0.0,
                .studySpeech: 0.85,
                .ambient: 0.0,
                .master: 1.0
            ],
            muted: [.music, .ambient]
        ),
        MixerPreset(
            id: "pure_music",
            name: "纯听歌模式",
            subtitle: "音乐 100% · 单词静音",
            systemImage: "play.circle.fill",
            volumes: [
                .music: 1.0,
                .studySpeech: 0.0,
                .ambient: 0.0,
                .master: 1.0
            ],
            muted: [.studySpeech, .ambient]
        ),
        MixerPreset(
            id: "focus_study",
            name: "沉浸背词",
            subtitle: "白噪音 20% · 单词 100%",
            systemImage: "brain.head.profile",
            volumes: [
                .music: 0.0,
                .studySpeech: 1.0,
                .ambient: 0.20,
                .master: 1.0
            ],
            muted: [.music]
        )
    ]
}
