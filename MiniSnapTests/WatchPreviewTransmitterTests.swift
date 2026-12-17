import UIKit
import XCTest
@testable import MiniSnap

final class WatchPreviewTransmitterTests: XCTestCase {
    @MainActor
    func testPreviewHasTargetPixelDimensions() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        let data = try XCTUnwrap(WatchPreviewTransmitter().previewData(from: image))
        let decoded = try XCTUnwrap(UIImage(data: data)?.cgImage)
        XCTAssertEqual(decoded.width, 180)
        XCTAssertEqual(decoded.height, 240)
    }
}
