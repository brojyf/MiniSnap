import CoreGraphics
import CoreVideo
import XCTest
@testable import MiniSnap

final class LumaAnalyzerTests: XCTestCase {
    @MainActor
    func testPortraitVisionFaceSamplesCorrespondingLandscapeSensorRegion() throws {
        let buffer = try makeBuffer { x, y in
            (x >= 72 && x < 96 && y >= 70 && y < 90) ? 32 : 128
        }
        let result = try XCTUnwrap(LumaAnalyzer.measurement(
            pixelBuffer: buffer, subjectBounds: CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.2),
            subjectDetection: .face, distance: 1.5
        ))
        XCTAssertEqual(result.input.faceLuma, 32.0 / 255, accuracy: 0.03)
    }

    @MainActor
    func testCompletelyBlackFrameStillProducesMeteringInput() throws {
        let buffer = try makeBuffer { _, _ in 0 }
        let result = try XCTUnwrap(LumaAnalyzer.measurement(
            pixelBuffer: buffer, subjectBounds: nil, subjectDetection: .centerSubject, distance: 1.5, sceneEV100: 1
        ))
        XCTAssertEqual(result.input.sceneLuma, 0)
        XCTAssertEqual(result.input.sceneEV100, 1)
    }

    @MainActor
    func testSceneStatisticsExcludeOutsideTheMini99Viewfinder() throws {
        let buffer = try makeBuffer { _, y in (y < 5 || y >= 95) ? 255 : 128 }
        let result = try XCTUnwrap(LumaAnalyzer.measurement(
            pixelBuffer: buffer, subjectBounds: nil, subjectDetection: .centerSubject, distance: 1.5
        ))
        XCTAssertEqual(result.input.sceneLuma, 128.0 / 255, accuracy: 0.002)
        XCTAssertEqual(result.input.highlightRatio, 0)
    }

    private func makeBuffer(luma: (Int, Int) -> UInt8) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(kCFAllocatorDefault, 120, 100,
                                         kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &buffer), kCVReturnSuccess)
        let result = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(result, [])
        defer { CVPixelBufferUnlockBaseAddress(result, []) }
        let bytes = CVPixelBufferGetBaseAddressOfPlane(result, 0)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(result, 0)
        for y in 0..<100 {
            for x in 0..<120 { bytes[y * stride + x] = luma(x, y) }
        }
        return result
    }
}
