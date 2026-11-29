# SoundMix — iPhone 无闪避多通道独立调音 App

基于 **[AudioKit 5](https://github.com/AudioKit/AudioKit)** + **SwiftUI** 构建的纯标准 iOS 应用（无需越狱、无需重签其他 App）。

## 核心特性

1. **彻底消除背景音乐闪避（Audio Ducking）**：
   - 统一锁定 `AVAudioSession` 为 `.playback` + `[.mixWithOthers]`，绝不触发 `.duckOthers`。
   - **兼容外部音乐 App**：在后台播放 Apple Music / 网易云 / QQ 音乐时，在本 App 背单词发声不会再压低外部音乐音量。
2. **多通道独立调音台**：
   - 基于 AudioKit `AudioEngine` + `AudioPlayer` + `Mixer` 实现本地音乐、环境白噪音、主输出的独立音量调节（支持 0%–150% 增益）。
   - 背单词发音通道独立绑定音量（0%–100%），支持一键场景预设。
3. **内置背单词 + 词表导入 + 网页学习容器**：
   - 支持 CSV / TSV / TXT 词表导入（格式：`单词,释义,音标,例句`）。
   - 支持从 iPhone「文件」导入本地 MP3/M4A/WAV/FLAC 并支持锁屏后台控制。
   - 内置 `WKWebView` 网页学习容器（AnkiWeb、剑桥词典等）。

## 安装到未越狱 iPhone 步骤

> 当前 Mac 仅安装了 Command Line Tools，真机打包安装需要完整的 Xcode。

1. 从 Mac App Store 安装 **Xcode**（15.0 或更高版本）。
2. 安装 XcodeGen（如果尚未安装）：
   ```bash
   brew install xcodegen
   ```
3. 生成 Xcode 工程并打开：
   ```bash
   cd SoundMix
   xcodegen generate
   open SoundMix.xcodeproj
   ```
4. 在 Xcode 中选中 `SoundMix` Target → **Signing & Capabilities**：
   - 登录你的普通免费 Apple ID（Team 选择 Personal Team）。
   - 将 `Bundle Identifier` 改为唯一值（例如 `com.yourname.soundmix`）。
5. 用数据线连接 iPhone，在顶部设备选择你的 iPhone，点击 **Run (⌘R)** 即可安装。
6. 首次运行需在 iPhone 上前往 **设置 → 通用 → VPN 与设备管理** 信任开发者证书。

## 运行核心逻辑单元测试（无需 Xcode）

```bash
cd SoundMixCore
swift test
```
