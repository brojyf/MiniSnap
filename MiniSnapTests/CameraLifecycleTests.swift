import AVFoundation
import XCTest
@testable import MiniSnap

final class CameraLifecycleTests: XCTestCase {
    @MainActor
    func testInterruptionClearsAdviceAndUpdatesStatus() async {
        let viewModel = CameraViewModel()
        NotificationCenter.default.post(name: AVCaptureSession.wasInterruptedNotification, object: viewModel.session)
        await Task.yield()
        XCTAssertEqual(viewModel.statusText, "相机已暂停")
        XCTAssertNil(viewModel.recommendation)
    }

    @MainActor
    func testInterruptionEndedUpdatesStatus() async {
        let viewModel = CameraViewModel()
        NotificationCenter.default.post(name: AVCaptureSession.interruptionEndedNotification, object: viewModel.session)
        await Task.yield()
        XCTAssertEqual(viewModel.statusText, "正在恢复相机")
    }

    @MainActor
    func testRuntimeErrorClearsAdviceAndUpdatesStatus() async {
        let viewModel = CameraViewModel()
        NotificationCenter.default.post(name: AVCaptureSession.runtimeErrorNotification, object: viewModel.session)
        await Task.yield()
        XCTAssertEqual(viewModel.statusText, "相机出错，正在重启")
        XCTAssertNil(viewModel.recommendation)
    }
}
