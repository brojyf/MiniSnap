import XCTest
import UIKit
@testable import MiniSnap

final class MainScreenTextTests: XCTestCase {
    func testDistanceText() {
        XCTAssertEqual(ControlSummary.distanceText(automatic: 1.2, manual: 3), "自动 1.2 m")
        XCTAssertEqual(ControlSummary.distanceText(automatic: nil, manual: 2.5), "手动 2.5 m")
    }

    func testHeadline() {
        let meter = Mini99Meter(ev100: 5)
        let control = ExposureControl(shootingMode: .normal, focusMode: .standard, ev: .l, flash: .off)
        var recommendation = ExposureRecommendation(control: control, confidence: 1, reasons: [], warnings: [], meter: meter)
        XCTAssertEqual(ControlSummary.headline(for: recommendation, subjectDetection: .face), "人脸测光 · 参考快门 \(meter.shutterText(exposure: .l))")
        recommendation = ExposureRecommendation(control: ExposureControl(shootingMode: .bulb, focusMode: .standard, ev: .n, flash: .off), confidence: 1, reasons: [], warnings: [], meter: meter)
        XCTAssertEqual(ControlSummary.headline(for: recommendation, subjectDetection: .person), "人物测光 · B 门按住约 \(meter.shutterText())")
        recommendation.meter = nil
        XCTAssertEqual(ControlSummary.headline(for: recommendation, subjectDetection: .centerSubject), "中心测光 · 仅按画面明暗估算")
    }

    func testExportScaleAndDimensions() {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in UIColor.white.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 10, height: 10)) }
        for image in [PhotoExportRenderer.framedPhoto(photo: photo), PhotoExportRenderer.recommendationImage(photo: photo, recommendation: nil)] {
            XCTAssertEqual(image.scale, 1)
            XCTAssertEqual(image.cgImage?.width, 1176)
            XCTAssertEqual(image.cgImage?.height, 1816)
        }
    }
}
