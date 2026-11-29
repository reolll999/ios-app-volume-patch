# AppAudioPatch — 免越狱 iPhone 单 App 独立音量 & 禁闪避补丁

专为 **「不背单词 + 网易云音乐」**、**「不背单词 + 小宇宙」** 等多 App 同时发声场景设计的轻量级免越狱补丁（`.dylib`）。

## 装好后的效果
1. **不再压低后台音乐/播客**：在「不背单词」里点击单词发音时，后台正在放的网易云音乐 / 小宇宙音量完全保持平稳，不再忽大忽小。
2. **App 内独立音量滑块**：屏幕侧边有一个可拖动、半透明的小悬浮球（也可在设置里隐藏，隐藏后**三指轻点屏幕**随时呼出），可随时调节当前 App 的独立音量（0%–100%）或一键静音。
3. **支持双边注入**：
   - **最省事用法**：只给「不背单词」注入补丁，网易云 / 小宇宙照常使用 App Store 正版。手机侧边键调好网易云/小宇宙音量，再拉「不背单词」里的小滑块对齐。
   - **进阶用法**：把同一个 `AppAudioPatch.dylib` 同时注入「不背单词」和「网易云 / 小宇宙」，两边各自拥有独立音量条，互不干扰。

---

## 第一步：获取 `AppAudioPatch.dylib`

有两种方式（任选其一）：

### 方式 A：本机有 Xcode（最快）
```bash
cd AppAudioPatch
chmod +x scripts/build_dylib.sh
./scripts/build_dylib.sh
```
生成的文件位于 `AppAudioPatch/build/AppAudioPatch.dylib`。

### 方式 B：不想在 Mac 上装 10GB+ 的 Xcode（GitHub 云端编译）
1. 将本仓库推送到你的 GitHub（私有仓库也可以）。
2. 打开仓库顶部的 **Actions → Build AppAudioPatch.dylib → Run workflow**。
3. 等待约 1 分钟，在运行结果的 **Artifacts** 里直接下载 `AppAudioPatch.dylib`。

---

## 第二步：准备目标 App 的脱壳 IPA

你需要目标 App（例如「不背单词」）的未加密 `.ipa` 文件（常见方式如从开源砸壳库 / IPA 资源站下载对应版本，或通过已越狱设备/抓包工具提取）。

---

## 第三步：注入补丁并安装到未越狱 iPhone（推荐 Sideloadly）

1. 在电脑上下载并打开 **[Sideloadly](https://sideloadly.io/)**（免费，支持 macOS / Windows）。
2. 用数据线连接 iPhone，在 Sideloadly 里输入你的普通免费 Apple ID。
3. 将「不背单词」的 `.ipa` 拖进 Sideloadly。
4. 点击 **Advanced Options（高级选项）**：
   - 勾选 **Inject dylibs/frameworks** → 点击 **+ dylib/deb/bundle** → 选中刚才的 `AppAudioPatch.dylib`。
   - **不要**勾选需要越狱的 CydiaSubstrate（本补丁零越狱依赖，纯原生运行）。
5. 点击 **Start**，等待自动注入、签名并安装到你的 iPhone。
6. 首次打开前，去 iPhone **「设置 → 通用 → VPN 与设备管理」** 信任你的 Apple ID 开发者证书；同时在 **「设置 → 隐私与安全性 → 开发者模式」** 打开开发者模式（iOS 16+）。

> 💡 **免插电脑 7 天自动续签**：如果需要长期稳定使用，可以先用 Sideloadly 导出注入后的 `.ipa`（Export IPA），再用 **[SideStore](https://sidestore.io/)** 在手机上安装，即可连 Wi-Fi 一键续签。

---

## 第四步：真机验证清单

1. 先打开正版 **网易云音乐** 或 **小宇宙** 开始播放。
2. 打开注入补丁后的 **不背单词**：
   - 点击单词发音 → 确认后台音乐/播客**没有变小**。
   - 点击屏幕侧边悬浮球（或**三指轻点屏幕**）→ 拖动独立音量条到 30% / 100% / 静音 → 确认单词发音大小实时跟随变化。
3. 划掉后台重新打开「不背单词」→ 确认上次调好的音量自动记住。
