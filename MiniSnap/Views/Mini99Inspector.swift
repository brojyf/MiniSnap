import SwiftUI

struct Mini99Inspector: View {
    @ObservedObject var camera: CameraViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("滤镜模拟") {
                    if let preview = camera.simulationPreview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 220)
                            .accessibilityLabel("当前色彩与曝光模拟预览")
                    }
                    Picker("色彩效果", selection: $camera.simulation.effect) {
                        ForEach(Mini99ColorEffect.allCases) { effect in
                            Text("\(effect.rawValue) · \(effect.localizedName)").tag(effect)
                        }
                    }
                    Picker("模拟亮度", selection: $camera.simulation.exposure) {
                        ForEach(ExposureValue.allCases) { exposure in
                            Text("\(exposure.rawValue) (\(exposure.stops, specifier: "%+.2f") EV)").tag(exposure)
                        }
                    }
                    Toggle("暗角", isOn: $camera.simulation.vignette)
                    Text("模拟亮度相对于手机画面，与下方相机推荐档位独立。色彩与暗角为近似效果；真机使用 LED 曝光相纸，漏光有 5 种随机图案，此处只演示一种。预览不模拟闪光补光。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("测光与拍摄建议") {
                    if let recommendation = camera.recommendation {
                        if let meter = recommendation.meter {
                            LabeledContent("估算 EV100", value: String(format: "%.1f", meter.ev100))
                            LabeledContent("N 档参考快门", value: meter.shutterText())
                            LabeledContent("模拟档参考快门", value: meter.shutterText(exposure: camera.simulation.exposure))
                        } else {
                            Text("曝光元数据暂不可用或自动曝光正在调整；当前仅显示画面明暗建议。")
                        }
                        LabeledContent("模式", value: recommendation.control.shootingMode.localizedName)
                        LabeledContent("推荐曝光", value: "\(recommendation.control.ev.rawValue) (\(String(format: "%+.2f", recommendation.control.ev.stops)) EV)")
                        LabeledContent("闪光", value: recommendation.control.flash.localizedName)
                        ForEach(recommendation.reasons, id: \.self) { Text($0).font(.subheadline) }
                        ForEach(recommendation.warnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                        }
                    } else {
                        Text(camera.statusText)
                    }
                    Text("按 ISO 800、f/12.7 计算环境光参考快门，不是相机实际快门。手机测光未经胶片标定，自动曝光程序、暗角进光量、LED 与闪光输出均无法精确预测。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("主体距离") {
                    if let distance = camera.automaticDistance {
                        LabeledContent("自动估算", value: String(format: "%.2f 米", distance))
                    } else {
                        Text("暂无有效深度读数，请手动设置距离。")
                            .font(.caption)
                        Slider(value: $camera.manualDistance, in: 0.2...6, step: 0.05) {
                            Text("主体距离")
                        }
                        LabeledContent("手动距离", value: String(format: "%.2f 米", camera.manualDistance))
                    }
                    Text("镜头环：0.3–0.6 米近摄，0.6–3 米标准，3 米至无穷远为远景。闪光有效范围约 0.3–2.7 米。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("保存模拟照片") {
                    Button("保存相框照片", action: camera.saveFramedPhoto)
                    Button("保存推荐参数图", action: camera.saveRecommendationPhoto)
                    if let status = camera.saveStatusText { Text(status).font(.caption) }
                }
                .disabled(camera.simulationPreview == nil || camera.isSavingPhoto)

                Section("Mini 99 官方配置") {
                    LabeledContent("镜头", value: "60 mm · f/12.7")
                    LabeledContent("相纸", value: "ISO 800 · 画面 46 × 62 mm")
                    LabeledContent("自动快门", value: "1.8 秒至 1/400 秒")
                    LabeledContent("B 门", value: "最长 10 秒")
                    LabeledContent("自动测光范围", value: "LV 5.0–14.8 (ISO 800)")
                    Text("普通：自动曝光；室内：慢速同步闪光；运动：减少运动模糊；双重曝光：合并两次曝光；B 门：按住快门曝光。")
                    Text("近摄不能用室内或运动模式，L+ 会变为 L。室内及运动模式不能关闭闪光。B 门关闭闪光时亮度只能为 N。双重曝光时 LED 只在其中一次曝光点亮。")
                    Text("闪光选项：自动、强制闪光、防红眼、关闭。软件根据场景建议强制闪光或关闭。")
                    Link("富士官方规格", destination: URL(string: "https://www.instax.com/mini99/zhs/spec/")!)
                    Link("富士官方使用说明书（第 10–14 页）", destination: URL(string: "https://instax.com/mini99/assets/pdf/manual_naen.pdf")!)
                }
                .font(.subheadline)
            }
            .navigationTitle("Mini 99 测光与模拟")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .alert("需要相册权限", isPresented: $camera.showsPhotoPermissionAlert) {
            Button("打开设置") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许 MiniSnap 添加照片，才能保存相框照片和参数图。")
        }
    }
}
