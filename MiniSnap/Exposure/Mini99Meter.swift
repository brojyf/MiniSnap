import Foundation

nonisolated struct Mini99Meter: Equatable {
    static let filmISO = 800.0
    static let aperture = 12.7
    static let shortestAutoDuration = 1.0 / 400
    static let longestAutoDuration = 1.8
    static let longestBulbDuration = 10.0

    let ev100: Double

    static func ev100(aperture: Double, duration: Double, iso: Double) -> Double? {
        guard aperture.isFinite, duration.isFinite, iso.isFinite,
              aperture > 0, duration > 0, iso > 0 else { return nil }
        let value = 2 * log2(aperture) - log2(duration) - log2(iso / 100)
        return value.isFinite ? value : nil
    }

    // Reference at the published f/12.7 aperture, not a prediction of the AE program.
    func referenceDuration(exposure: ExposureValue = .n) -> Double {
        Self.aperture * Self.aperture / (pow(2, ev100) * Self.filmISO / 100) * pow(2, exposure.stops)
    }

    var needsSupport: Bool { referenceDuration() > 1.0 / 60 }
    var needsBulb: Bool { referenceDuration() > Self.longestAutoDuration }
    var exceedsBulbLimit: Bool { referenceDuration() > Self.longestBulbDuration }

    func shutterText(exposure: ExposureValue = .n) -> String {
        let duration = referenceDuration(exposure: exposure)
        if duration >= 1 {
            return String(format: "%.1f 秒", duration)
        }
        return String(format: "1/%.0f 秒", 1 / duration)
    }

    var warnings: [String] {
        var result: [String] = []
        if exceedsBulbLimit {
            result.append("参考曝光超过 B 门 10 秒上限；增加照明或改变拍摄时间")
        } else if needsBulb {
            result.append("参考曝光超过自动快门 1.8 秒，静态场景可尝试 B 门")
        } else if needsSupport {
            result.append("参考快门慢于 1/60 秒，稳住相机并避免主体移动")
        }
        if referenceDuration() < Self.shortestAutoDuration {
            result.append("f/12.7 参考快门快于 1/400 秒；实际结果取决于相机自动曝光程序")
        }
        return result
    }
}
