import AVKit
import SwiftUI
import UIKit

/// 用官方 AVCaptureEventInteraction(iOS 17.2+)接管硬件音量键拍照：
/// primary 对应音量↓（及 Action 键 / Camera Control / H2 AirPods），secondary 对应音量↑。
/// 直接拿硬件按键事件，避免 outputVolume KVO + 重置音量那套会漏按、依赖音频会话的 hack。
struct VolumeButtonCaptureView: UIViewRepresentable {
    let onVolumeDown: () -> Void
    let onVolumeUp: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false

        let interaction = AVCaptureEventInteraction(
            primary: { event in            // 音量↓ → 保存相框照片
                if event.phase == .began {
                    context.coordinator.onVolumeDown()
                }
            },
            secondary: { event in          // 音量↑ → 保存参数图
                if event.phase == .began {
                    context.coordinator.onVolumeUp()
                }
            }
        )
        interaction.isEnabled = true
        view.addInteraction(interaction)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onVolumeDown = onVolumeDown
        context.coordinator.onVolumeUp = onVolumeUp
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onVolumeDown: onVolumeDown, onVolumeUp: onVolumeUp)
    }

    final class Coordinator {
        var onVolumeDown: () -> Void
        var onVolumeUp: () -> Void

        init(onVolumeDown: @escaping () -> Void, onVolumeUp: @escaping () -> Void) {
            self.onVolumeDown = onVolumeDown
            self.onVolumeUp = onVolumeUp
        }
    }
}
