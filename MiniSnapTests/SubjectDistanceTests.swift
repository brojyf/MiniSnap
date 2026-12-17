import AVFoundation
import ImageIO
import XCTest
@testable import MiniSnap

final class SubjectDistanceTests: XCTestCase {
    @MainActor
    func testSubjectBeyondFiveMetersIsMeasuredInsteadOfNearbyStrayPixels() throws {
        // 主体 8 米，仅少量像素落在 1 米前景
        let depthData = try makeDepthData { x, _ in x == 10 ? 1 : 8 }
        let distance = try XCTUnwrap(DepthDistanceEstimator.distanceMeters(
            from: depthData, subjectBounds: CGRect(x: 0, y: 0, width: 1, height: 1)
        ))

        XCTAssertEqual(distance, 8, accuracy: 0.01)
        XCTAssertEqual(Mini99FocusMode.recommended(for: distance), .landscape)
    }

    @MainActor
    func testAutomaticDistanceSurvivesBriefDropoutButExpiresWhenStale() {
        var tracker = AutomaticDistanceTracker()
        let start = Date(timeIntervalSince1970: 0)

        XCTAssertNil(tracker.update(reading: nil, at: start))
        XCTAssertEqual(tracker.update(reading: 0.5, at: start), 0.5)
        XCTAssertEqual(tracker.update(reading: nil, at: start.addingTimeInterval(1)), 0.5)
        XCTAssertNil(tracker.update(reading: nil, at: start.addingTimeInterval(2)))
        XCTAssertEqual(tracker.update(reading: 3, at: start.addingTimeInterval(2.2)), 3)
    }

    private func makeDepthData(depth: (Int, Int) -> Float32) throws -> AVDepthData {
        let width = 40, height = 30
        var pixels: [Float32] = []
        for y in 0..<height {
            for x in 0..<width { pixels.append(depth(x, y)) }
        }
        let representation: [AnyHashable: Any] = [
            kCGImageAuxiliaryDataInfoData: pixels.withUnsafeBytes { Data($0) },
            kCGImageAuxiliaryDataInfoDataDescription: [
                kCGImagePropertyWidth: width,
                kCGImagePropertyHeight: height,
                kCGImagePropertyBytesPerRow: width * MemoryLayout<Float32>.stride,
                kCGImagePropertyPixelFormat: kCVPixelFormatType_DepthFloat32
            ]
        ]
        return try AVDepthData(fromDictionaryRepresentation: representation)
    }
}
