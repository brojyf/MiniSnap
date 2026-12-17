import AVFoundation
import SwiftUI

struct ContentView: View {
    @Environment(\.openURL) private var openURL
    @StateObject private var camera = CameraViewModel()
    @State private var showsInspector = false
    @StateObject private var motionRotation = MotionRotationObserver()
    private let previewRecommendation: ExposureRecommendation?

    init(previewRecommendation: ExposureRecommendation? = nil) {
        self.previewRecommendation = previewRecommendation
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                background

                VStack(spacing: 0) {
                    HStack {
                        AppTitleView()
                        Button {
                            showsInspector = true
                        } label: {
                            Label("滤镜 · 测光", systemImage: "slider.horizontal.3")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                    if camera.authorizationStatus == .authorized || previewRecommendation != nil {
                        Text("音量− 存照片 · 音量＋ 存参数图")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                RecommendationPanel(
                    recommendation: previewRecommendation ?? camera.recommendation,
                    subjectDetection: previewRecommendation == nil ? camera.measurement?.input.subjectDetection ?? .centerSubject : .face,
                    authorizationStatus: previewRecommendation == nil ? camera.authorizationStatus : .authorized,
                    statusText: camera.statusText,
                    rotationAngle: motionRotation.rotationAngle,
                    distanceText: ControlSummary.distanceText(automatic: camera.automaticDistance, manual: camera.manualDistance),
                    onDistanceTap: { showsInspector = true },
                    requestAccess: camera.requestAccessAndStart
                )
                .padding(.horizontal, InstaxMiniLayout.bottomPanelPadding)
                .offset(y: max(0, geometry.safeAreaInsets.bottom - InstaxMiniLayout.bottomPanelPadding))
                .ignoresSafeArea(.container, edges: .bottom)

                if camera.isSavingPhoto || camera.saveStatusText != nil {
                    SaveFeedbackOverlay(
                        saveStatusText: camera.saveStatusText,
                        isSavingPhoto: camera.isSavingPhoto
                    )
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
        }
        .animation(.snappy(duration: 0.28), value: camera.isSavingPhoto)
        .animation(.snappy(duration: 0.28), value: camera.saveStatusText)
        .sheet(isPresented: $showsInspector) {
            Mini99Inspector(camera: camera)
        }
        .alert("需要相册权限", isPresented: $camera.showsPhotoPermissionAlert) {
            Button("打开设置") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请在系统设置中允许 MiniSnap 添加照片，才能保存相框照片和参数图。")
        }
        .task {
            motionRotation.start()

            if previewRecommendation == nil {
                camera.requestAccessAndStart()
            }
        }
        .overlay {
            VolumeButtonCaptureView(
                onVolumeDown: camera.saveFramedPhoto,
                onVolumeUp: camera.saveRecommendationPhoto
            )
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
        .onDisappear {
            motionRotation.stop()

            if previewRecommendation == nil {
                camera.stop()
            }
        }
    }

    @ViewBuilder
    private var background: some View {
        if previewRecommendation != nil {
            Color(red: 0.07, green: 0.08, blue: 0.08)
                .ignoresSafeArea()
        } else {
            InstaxMiniCameraPreview(
                session: camera.session,
                showsCameraPreview: camera.authorizationStatus == .authorized,
                simulationPreview: camera.simulation.isEnabled ? camera.simulationPreview : nil
            )
        }
    }
}

private struct AppTitleView: View {
    var body: some View {
        HStack {
            Text("MiniSnap")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
            Spacer()
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView(previewRecommendation: previewRecommendation)
    }

    private static var previewRecommendation: ExposureRecommendation {
        ExposureRecommendation(
            control: ExposureControl(
                shootingMode: .normal,
                focusMode: .standard,
                ev: .n,
                flash: .off
            ),
            confidence: 0.86,
            reasons: ["预览用 mock 参数"],
            warnings: []
        )
    }
}
