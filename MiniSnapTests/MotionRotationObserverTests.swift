import SwiftUI
import XCTest
@testable import MiniSnap

final class MotionRotationObserverTests: XCTestCase {
    @MainActor
    func testFlatPhoneHasNoReliableOrientation() {
        XCTAssertNil(MotionRotationObserver.angle(forGravityX: 0.05, y: -0.04))
        XCTAssertEqual(MotionRotationObserver.angle(forGravityX: 0.02, y: -0.98), .degrees(0))
        XCTAssertEqual(MotionRotationObserver.angle(forGravityX: 0.95, y: -0.1), .degrees(-90))
        XCTAssertEqual(MotionRotationObserver.angle(forGravityX: -0.95, y: -0.1), .degrees(90))
    }
}
