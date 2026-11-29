import SoundMixCore
import SwiftUI

/// 类似 Windows 音量合成器的多通道独立调音台
struct MixerSheetView: View {
    @EnvironmentObject private var mixerStore: MixerStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // 场景预设
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(MixerPreset.builtInPresets) { preset in
                                let isSelected = mixerStore.activePresetID == preset.id
                                Button {
                                    mixerStore.apply(preset: preset)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Image(systemName: preset.systemImage)
                                            Text(preset.name)
                                                .font(.subheadline.weight(.semibold))
                                        }
                                        Text(preset.subtitle)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(10)
                                    .background(
                                        isSelected
                                            ? Color.accentColor.opacity(0.18)
                                            : Color(.tertiarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: 12)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(
                                                isSelected ? Color.accentColor : Color.clear,
                                                lineWidth: 1.5
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("一键场景预设")
                }

                // 独立通道滑块
                Section {
                    ForEach(AudioChannelKind.allCases) { kind in
                        channelRow(for: kind)
                    }
                } header: {
                    Text("独立通道音量（AudioKit 支持最高 150% 增益）")
                } footer: {
                    Text("提示：如果背景音乐来自外部 App（如 Apple Music / 网易云），可静音「背景音乐」通道，只调节「背单词发音」滑块即可与外部音乐精准平衡，且外部音乐不会闪避。")
                }
            }
            .navigationTitle("多通道调音台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("重置") {
                        mixerStore.resetDefaults()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }

    private func channelRow(for kind: AudioChannelKind) -> some View {
        let state = mixerStore.state(for: kind)
        let percent = Int((state.effectiveVolume * 100).rounded())

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: kind.systemImage)
                    .foregroundStyle(state.isMuted ? Color.secondary : Color.accentColor)
                    .frame(width: 22)

                Text(kind.displayName)
                    .font(.subheadline.weight(.medium))

                Spacer()

                Text("\(percent)%")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(state.isMuted ? .secondary : .primary)

                Button {
                    mixerStore.toggleMute(for: kind)
                } label: {
                    Image(systemName: state.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundStyle(state.isMuted ? .red : .accentColor)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
            }

            Slider(
                value: Binding(
                    get: { state.volume },
                    set: { newValue in
                        mixerStore.setVolume(newValue, for: kind)
                    }
                ),
                in: 0...kind.maxVolume,
                step: 0.05
            )
            .tint(state.isMuted ? .gray : .accentColor)
        }
        .padding(.vertical, 4)
    }
}
