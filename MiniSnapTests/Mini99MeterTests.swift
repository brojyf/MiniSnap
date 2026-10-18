import XCTest
@testable import MiniSnap

final class Mini99MeterTests: XCTestCase {
    @MainActor
    func testExposureDialUsesOfficialUnevenStops() {
        XCTAssertEqual(ExposureValue.lPlus.stops, 1)
        XCTAssertEqual(ExposureValue.l.stops, 2.0 / 3)
        XCTAssertEqual(ExposureValue.n.stops, 0)
        XCTAssertEqual(ExposureValue.d.stops, -2.0 / 3)
        XCTAssertEqual(ExposureValue.dMinus.stops, -5.0 / 3)
    }

    @MainActor
    func testMeterConvertsPhoneSettingsToEV100() throws {
        let ev = try XCTUnwrap(Mini99Meter.ev100(aperture: 2, duration: 1.0 / 100, iso: 200))
        XCTAssertEqual(ev, log2(200), accuracy: 0.0001)
        XCTAssertNil(Mini99Meter.ev100(aperture: 0, duration: 1, iso: 100))
        XCTAssertNil(Mini99Meter.ev100(aperture: 2, duration: .nan, iso: 100))
        XCTAssertNil(Mini99Meter.ev100(aperture: 2, duration: 1, iso: .infinity))
    }

    @MainActor
    func testISO800ReferenceShutterAndCompensation() {
        let meter = Mini99Meter(ev100: 8)
        XCTAssertEqual(meter.referenceDuration(), 12.7 * 12.7 / 2048, accuracy: 0.00001)
        XCTAssertEqual(meter.referenceDuration(exposure: .lPlus), meter.referenceDuration() * 2, accuracy: 0.00001)
        XCTAssertEqual(meter.referenceDuration(exposure: .dMinus), meter.referenceDuration() * pow(2, -5.0 / 3), accuracy: 0.00001)
    }

    @MainActor
    func testMeterDetectsSlowShutterAndBulbLimitWithoutClamping() {
        XCTAssertTrue(Mini99Meter(ev100: 5).needsSupport)
        XCTAssertTrue(Mini99Meter(ev100: 3).needsBulb)
        XCTAssertTrue(Mini99Meter(ev100: 0).exceedsBulbLimit)
        XCTAssertFalse(Mini99Meter(ev100: 8).needsBulb)
    }

    @MainActor
    func testDarkAutoExposedPhoneImageStillUsesMetadataForLowLight() {
        let input = ExposureInput(faceLuma: 0.5, sceneLuma: 0.5, highlightRatio: 0.02,
                                  faceAreaRatio: 0.1, distance: 1.5, sceneEV100: 5)
        let recommendation = ExposureAdvisor.decide(input)
        XCTAssertEqual(recommendation.control.shootingMode, .indoor)
        XCTAssertEqual(recommendation.control.flash, .fill)
    }

    @MainActor
    func testBacklitSubjectBeyondFlashRangeDoesNotRecommendFill() {
        let input = ExposureInput(faceLuma: 0.3, sceneLuma: 0.72, highlightRatio: 0.18,
                                  faceAreaRatio: 0.1, distance: 4)
        XCTAssertEqual(ExposureAdvisor.decide(input).control.flash, .off)
    }

    @MainActor
    func testRecommendationsRespectModeRestrictionsAcrossScenes() {
        for distance in [0.24, 0.45, 1.5, 3.2] {
            for luma in [0.08, 0.18, 0.5, 0.8] {
                let input = ExposureInput(faceLuma: luma, sceneLuma: luma, highlightRatio: 0.02,
                                          faceAreaRatio: 0.1, distance: distance)
                let control = ExposureAdvisor.decide(input).control
                if control.focusMode == .macro {
                    XCTAssertNotEqual(control.shootingMode, .indoor)
                    XCTAssertNotEqual(control.shootingMode, .sports)
                }
                if control.shootingMode == .indoor || control.shootingMode == .sports {
                    XCTAssertEqual(control.flash, .fill)
                }
                if control.shootingMode == .bulb && control.flash == .off {
                    XCTAssertEqual(control.ev, .n)
                }
            }
        }
    }
}
