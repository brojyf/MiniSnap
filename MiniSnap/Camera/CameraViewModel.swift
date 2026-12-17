import AVFoundation
import Combine
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UIKit
import Vision

final class CameraViewModel: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: AVAuthorizationStatus
    @Published private(set) var recommendation: ExposureRecommendation?
    @Published private(set) var measurement: SceneMeasurement?
    @Published private(set) var statusText = "等待相机权限"
    @Published private(set) var automaticDistance: Double? {
        didSet { updateAnalysisDistance() }
    }
    @Published private(set) var saveStatusText: String?
    @Published private(set) var isSavingPhoto = false
    @Published var showsPhotoPermissionAlert = false
    @Published private(set) var simulationPreview: UIImage?
    @Published var simulation = Mini99Simulation() {
        didSet {
            let settings = simulation
            analysisQueue.async { [weak self] in
                self?.renderSettings = settings
            }
        }
    }
    @Published var manualDistance = 1.5 {
        didSet { updateAnalysisDistance() }
    }

    let session = AVCaptureSession()

    // 无主体时，深度和亮度均采样取景区中心 42% 的范围
    private static let centerSubjectVisionBounds = CGRect(x: 0.29, y: 0.29, width: 0.42, height: 0.42)

    private let sessionQueue = DispatchQueue(label: "miniSnap.camera.session")
    private let analysisQueue = DispatchQueue(label: "miniSnap.camera.analysis")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let depthOutput = AVCaptureDepthDataOutput()
    private let imageContext = CIContext()
    private let watchPreviewTransmitter = WatchPreviewTransmitter()
    private let captureFeedback = UIImpactFeedbackGenerator(style: .medium)
    private var isConfigured = false
    private var lastAnalysisTime = Date.distantPast
    private var latestSubjectBounds: CGRect?
    private var renderSettings = Mini99Simulation()
    private var previewSettings = Mini99Simulation()
    private var lastPreviewTime = Date.distantPast
    private var captureDevice: AVCaptureDevice?
    private var analysisDistance = 1.5
    private var lastDepthTime = Date.distantPast
    private var distanceTracker = AutomaticDistanceTracker()
    private var recommendationStabilizer = RecommendationStabilizer()
    private var sessionObservers: [NSObjectProtocol] = []
    private var wantsSessionRunning = false
    private var isInterrupted = false

    override init() {
        authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
        super.init()
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isInterrupted = true
                self.clearAdvice()
                self.statusText = "相机已暂停"
            }
        })
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isInterrupted = false
                self?.statusText = "正在恢复相机"
            }
        })
        sessionObservers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.clearAdvice()
                self.statusText = "相机出错，正在重启"
                self.sessionQueue.async {
                    if self.isConfigured && !self.session.isRunning {
                        self.session.startRunning()
                    }
                }
            }
        })
    }

    deinit {
        sessionObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func clearAdvice() {
        recommendation = nil
        measurement = nil
        analysisQueue.async {
            self.recommendationStabilizer = RecommendationStabilizer()
            self.distanceTracker = AutomaticDistanceTracker()
        }
    }

    func requestAccessAndStart() {
        switch authorizationStatus {
        case .authorized:
            start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.authorizationStatus = granted ? .authorized : .denied
                    granted ? self.start() : self.updateDeniedStatus()
                }
            }
        case .denied, .restricted:
            updateDeniedStatus()
        @unknown default:
            updateDeniedStatus()
        }
    }

    func start() {
        wantsSessionRunning = true
        statusText = "正在启动相机"

        sessionQueue.async { [weak self] in
            guard let self else { return }

            if !self.isConfigured {
                self.configureSession()
            }

            guard self.isConfigured else { return }

            if !self.session.isRunning {
                self.session.startRunning()
            }

            guard self.session.isRunning else { return }

            DispatchQueue.main.async {
                guard self.wantsSessionRunning else { return }
                UIApplication.shared.isIdleTimerDisabled = true
                self.statusText = "请对准拍摄主体"
            }
        }
    }

    func stop() {
        wantsSessionRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func saveFramedPhoto() {
        saveLatestFrame(includingRecommendation: false)
    }

    func saveRecommendationPhoto() {
        saveLatestFrame(includingRecommendation: true)
    }

    private func configureSession() {
        session.beginConfiguration()

        // 按提案：优先使用更宽松的预设，便于放开变焦范围
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        } else if session.canSetSessionPreset(.photo) {
            session.sessionPreset = .photo
        } else if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else {
            session.sessionPreset = .high
        }

        guard let camera = makeBackCamera() else {
            session.commitConfiguration()
            publishUnsupportedDevice()
            return
        }

        guard let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input)
        else {
            session.commitConfiguration()
            publishStatus("无法打开后置相机")
            return
        }

        captureDevice = camera
        configureDepthFormat(for: camera)
        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.setSampleBufferDelegate(self, queue: analysisQueue)

        guard session.canAddOutput(videoOutput) else {
            session.commitConfiguration()
            publishStatus("无法读取相机画面")
            return
        }

        session.addOutput(videoOutput)
        configureDepthOutputIfAvailable()
        session.commitConfiguration()

        // 设置预览匹配 Mini 99 视角（并打印调试信息）
        configureMini99FieldOfView(for: camera)

        isConfigured = true
    }

    private func makeBackCamera() -> AVCaptureDevice? {
        // 自动测距优先：LiDAR(Pro) > DualWide/Triple/Dual(普通版双摄)。仅单广角的老机型不支持。
        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInLiDARDepthCamera,
            .builtInDualWideCamera,
            .builtInTripleCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]

        for deviceType in preferredTypes {
            if let device = AVCaptureDevice.default(deviceType, for: .video, position: .back) {
                return device
            }
        }

        return nil
    }

    private func configureDepthFormat(for camera: AVCaptureDevice) {
        guard let depthFormat = camera.activeFormat.supportedDepthDataFormats
            .filter({ CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_DepthFloat32 })
            .max(by: { first, second in
                let firstDimensions = CMVideoFormatDescriptionGetDimensions(first.formatDescription)
                let secondDimensions = CMVideoFormatDescriptionGetDimensions(second.formatDescription)
                return firstDimensions.width * firstDimensions.height < secondDimensions.width * secondDimensions.height
            })
        else {
            return
        }

        do {
            try camera.lockForConfiguration()
            camera.activeDepthDataFormat = depthFormat
            camera.unlockForConfiguration()
        } catch {
            publishStatus("无法启用自动测距")
        }
    }

    private func configureMini99FieldOfView(for camera: AVCaptureDevice) {
        let correctedFOV = camera.activeFormat.geometricDistortionCorrectedVideoFieldOfView
        let rawFOV = camera.activeFormat.videoFieldOfView
        let fieldOfView = correctedFOV > 0 ? correctedFOV : rawFOV

        // 启用深度后，可用变焦范围会被深度交付约束收紧；
        // min/maxAvailableVideoZoomFactor 已动态反映此约束，直接使用即可。
        let minZoom = camera.minAvailableVideoZoomFactor
        let maxZoom = camera.maxAvailableVideoZoomFactor

        let dimensions = CMVideoFormatDescriptionGetDimensions(camera.activeFormat.formatDescription)
        let visibleRect = CameraSamplingGeometry.viewfinderSensorRect(width: Int(dimensions.width), height: Int(dimensions.height))

        let zoomFactor = Mini99Framing.videoZoomFactor(
            cameraHorizontalFieldOfViewDegrees: Double(fieldOfView),
            visibleWidthFraction: Double(visibleRect.width) / Double(dimensions.width),
            minimumZoomFactor: minZoom,
            maximumZoomFactor: maxZoom
        )

        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            camera.videoZoomFactor = zoomFactor
        } catch {
            publishStatus("无法匹配 Mini 99 取景")
        }
    }

    private func configureDepthOutputIfAvailable() {
        guard session.canAddOutput(depthOutput) else {
            return
        }

        depthOutput.isFilteringEnabled = true
        depthOutput.setDelegate(self, callbackQueue: analysisQueue)
        session.addOutput(depthOutput)
    }

    private func analyze(pixelBuffer: CVPixelBuffer, sceneEV100: @autoclosure () -> Double?) {
        let now = Date()
        guard now.timeIntervalSince(lastAnalysisTime) >= 0.3 else {
            return
        }

        lastAnalysisTime = now

        let faceRequest = VNDetectFaceRectanglesRequest()
        let humanRequest = VNDetectHumanRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right)

        do {
            try handler.perform([faceRequest, humanRequest])
        } catch {
            publishStatus("主体检测失败")
            return
        }

        let visibleBounds = CameraSamplingGeometry.portraitVisionViewfinderRect(
            width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer)
        )
        let largestFace = faceRequest.results?.filter { visibleBounds.contains(CGPoint(x: $0.boundingBox.midX, y: $0.boundingBox.midY)) }.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })
        let largestHuman = humanRequest.results?.filter { visibleBounds.contains(CGPoint(x: $0.boundingBox.midX, y: $0.boundingBox.midY)) }.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })
        let subjectBounds: CGRect?
        let subjectDetection: SubjectDetection
        let nextStatusText: String

        if let largestFace {
            subjectBounds = largestFace.boundingBox
            subjectDetection = .face
            nextStatusText = "检测到人脸"
            latestSubjectBounds = largestFace.boundingBox
        } else if let largestHuman {
            subjectBounds = largestHuman.boundingBox
            subjectDetection = .person
            nextStatusText = "检测到人物，按人体估算"
            latestSubjectBounds = largestHuman.boundingBox
        } else {
            subjectBounds = nil
            subjectDetection = .centerSubject
            nextStatusText = "未检测到人物，按中心主体估算"
            latestSubjectBounds = CGRect(
                x: visibleBounds.minX + visibleBounds.width * Self.centerSubjectVisionBounds.minX,
                y: visibleBounds.minY + visibleBounds.height * Self.centerSubjectVisionBounds.minY,
                width: visibleBounds.width * Self.centerSubjectVisionBounds.width,
                height: visibleBounds.height * Self.centerSubjectVisionBounds.height
            )
        }

        guard let measurement = LumaAnalyzer.measurement(
            pixelBuffer: pixelBuffer,
            subjectBounds: subjectBounds,
            subjectDetection: subjectDetection,
            distance: analysisDistance,
            sceneEV100: sceneEV100()
        ) else {
            publishStatus("亮度分析失败")
            return
        }

        let recommendation = recommendationStabilizer.stabilize(ExposureAdvisor.decide(measurement.input))

        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isInterrupted else { return }
            self.measurement = measurement
            self.recommendation = recommendation
            self.statusText = nextStatusText
        }
    }

    private func publishSimulationPreview(from pixelBuffer: CVPixelBuffer) {
        let settings = renderSettings
        let photo = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        guard let preview = Mini99SimulationRenderer.render(photo: photo, settings: settings, context: imageContext)
        else { return }
        DispatchQueue.main.async { [weak self] in
            self?.previewSettings = settings
            self?.simulationPreview = preview
            self?.watchPreviewTransmitter.sendPreview(image: preview)
        }
    }

    private func sceneEV100(from sampleBuffer: CMSampleBuffer) -> Double? {
        guard let camera = captureDevice, !camera.isAdjustingExposure else { return nil }
        let exif = CMGetAttachment(sampleBuffer, key: kCGImagePropertyExifDictionary, attachmentModeOut: nil) as? [String: Any]
        let aperture = (exif?[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue ?? Double(camera.lensAperture)
        let duration = (exif?[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue ?? camera.exposureDuration.seconds
        let isoValues = exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber]
        let iso = isoValues?.first?.doubleValue ?? Double(camera.iso)
        return Mini99Meter.ev100(aperture: aperture, duration: duration, iso: iso)
    }

    private func saveLatestFrame(includingRecommendation: Bool) {
        guard !isSavingPhoto else {
            return
        }

        guard let frameImage = simulationPreview else {
            saveStatusText = "还没有可保存的画面"
            clearSaveStatusAfterDelay("还没有可保存的画面")
            return
        }

        let recommendation = recommendation
        let simulation = previewSettings

        // 提交保存的瞬间给一次触觉反馈，确认按键已识别（即便后续保存在后台进行）
        captureFeedback.impactOccurred()

        isSavingPhoto = true
        saveStatusText = "正在保存"

        // 渲染与编码均为重 CPU 操作，放到后台线程，避免冻结主线程影响连拍与 loading 动画
        Task.detached(priority: .userInitiated) {
            let finalStatus: String
            let needsPhotoPermission: Bool
            do {
                let image = includingRecommendation
                    ? PhotoExportRenderer.recommendationImage(photo: frameImage, recommendation: recommendation, simulation: simulation)
                    : PhotoExportRenderer.framedPhoto(photo: frameImage, simulation: simulation)

                try await PhotoLibrarySaver.save(image)
                finalStatus = includingRecommendation ? "已保存参数图" : "已保存相框照片"
                needsPhotoPermission = false
            } catch PhotoSaveError.notAuthorized {
                finalStatus = "没有相册写入权限"
                needsPhotoPermission = true
            } catch {
                finalStatus = "保存失败：\(error.localizedDescription)"
                needsPhotoPermission = false
            }

            await MainActor.run {
                self.showsPhotoPermissionAlert = needsPhotoPermission
                self.saveStatusText = finalStatus
                self.isSavingPhoto = false
                self.clearSaveStatusAfterDelay(finalStatus)
            }
        }
    }

    private func clearSaveStatusAfterDelay(_ statusText: String) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)

            if saveStatusText == statusText, !isSavingPhoto {
                saveStatusText = nil
            }
        }
    }

    private func publishStatus(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            self?.statusText = text
        }
    }

    private func publishUnsupportedDevice() {
        DispatchQueue.main.async { [weak self] in
            self?.statusText = "无法打开后置相机"
        }
    }

    private func publishAutomaticDistance(_ distance: Double?) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.automaticDistance != distance else { return }
            self.automaticDistance = distance
        }
    }

    private func updateAnalysisDistance() {
        let distance = automaticDistance ?? manualDistance
        analysisQueue.async { [weak self] in self?.analysisDistance = distance }
    }

    private func updateDeniedStatus() {
        statusText = "需要相机权限才能分析画面"
    }
}

extension CameraViewModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let now = Date()
        if now.timeIntervalSince(lastPreviewTime) >= 0.1 {
            lastPreviewTime = now
            publishSimulationPreview(from: pixelBuffer)
        }
        analyze(pixelBuffer: pixelBuffer, sceneEV100: sceneEV100(from: sampleBuffer))
    }
}

extension CameraViewModel: AVCaptureDepthDataOutputDelegate {
    func depthDataOutput(
        _ output: AVCaptureDepthDataOutput,
        didOutput depthData: AVDepthData,
        timestamp: CMTime,
        connection: AVCaptureConnection
    ) {
        let now = Date()
        guard let latestSubjectBounds, now.timeIntervalSince(lastDepthTime) >= 0.2 else {
            return
        }

        lastDepthTime = now
        let reading = DepthDistanceEstimator.distanceMeters(from: depthData, subjectBounds: latestSubjectBounds)
        publishAutomaticDistance(distanceTracker.update(reading: reading, at: now))
    }
}
