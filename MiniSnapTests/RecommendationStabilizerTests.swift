import XCTest
@testable import MiniSnap

final class RecommendationStabilizerTests: XCTestCase {
    @MainActor
    func testFlickerAroundThresholdKeepsCurrentRecommendation() {
        var stabilizer = RecommendationStabilizer()
        let standard = recommendation(distance: 2.95)
        let landscape = recommendation(distance: 3.05)

        XCTAssertEqual(stabilizer.stabilize(standard), standard)
        for _ in 0..<5 {
            XCTAssertEqual(stabilizer.stabilize(landscape).control, standard.control)
            XCTAssertEqual(stabilizer.stabilize(standard), standard)
        }
    }

    @MainActor
    func testPersistentChangeIsAcceptedOnThirdReading() {
        var stabilizer = RecommendationStabilizer()
        let standard = recommendation(distance: 1.5)
        let landscape = recommendation(distance: 4)

        _ = stabilizer.stabilize(standard)
        XCTAssertEqual(stabilizer.stabilize(landscape).control, standard.control)
        XCTAssertEqual(stabilizer.stabilize(landscape).control, standard.control)
        XCTAssertEqual(stabilizer.stabilize(landscape), landscape)
    }

    @MainActor
    func testPendingControlKeepsWarningFresh() {
        var stabilizer = RecommendationStabilizer()
        let current = recommendation(distance: 1.5)
        _ = stabilizer.stabilize(current)
        let result = stabilizer.stabilize(recommendation(distance: 0.24))
        XCTAssertEqual(result.control, current.control)
        XCTAssertEqual(result.primaryWarning, "距离太近，请退到 0.3 米外")
    }

    @MainActor
    func testSameControlStillRefreshesMeterReading() {
        var stabilizer = RecommendationStabilizer()
        _ = stabilizer.stabilize(recommendation(distance: 1.5, ev100: 12))

        XCTAssertEqual(stabilizer.stabilize(recommendation(distance: 1.5, ev100: 12.5)).meter?.ev100, 12.5)
    }

    @MainActor
    private func recommendation(distance: Double, ev100: Double = 12) -> ExposureRecommendation {
        ExposureAdvisor.decide(ExposureInput(faceLuma: 0.5, sceneLuma: 0.5, highlightRatio: 0.02,
                                             faceAreaRatio: 0.1, distance: distance, sceneEV100: ev100))
    }
}
