import AVFoundation
import Foundation

/// 统一管理 iOS AVAudioSession：
/// 核心目标：强制使用 .playback + [.mixWithOthers]，绝不启用 .duckOthers，
/// 确保 App 内背单词发声或网页发声时，既不压低内置音乐，也不压低外部音乐 App（如 Apple Music / 网易云）。
public final class AudioSessionManager {
    public static let shared = AudioSessionManager()

    private var observers: [NSObjectProtocol] = []

    private init() {
        registerNotifications()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// 配置并激活无闪避音频会话
    public func configureNoDuckingSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // 仅传入 .mixWithOthers，严格不包含 .duckOthers
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.mixWithOthers]
            )
            try session.setActive(true, options: [])
        } catch {
            print("[AudioSessionManager] 配置失败: \(error.localizedDescription)")
        }
    }

    private func registerNotifications() {
        let center = NotificationCenter.default

        let interruptionObserver = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
                return
            }

            if type == .ended {
                self?.configureNoDuckingSession()
            }
        }

        let routeObserver = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            self?.configureNoDuckingSession()
        }

        observers = [interruptionObserver, routeObserver]
    }
}
