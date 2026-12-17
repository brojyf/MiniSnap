import Foundation

/// 新档位连续出现多次后才切换，避免亮度或距离在阈值附近时建议来回跳动。
/// 警告始终使用最新结果。
struct RecommendationStabilizer {
    static let requiredConsecutiveCount = 3

    private var current: ExposureRecommendation?
    private var pendingControl: ExposureControl?
    private var pendingCount = 0

    mutating func stabilize(_ next: ExposureRecommendation) -> ExposureRecommendation {
        guard let current, next.control != current.control else {
            return accept(next)
        }

        pendingCount = next.control == pendingControl ? pendingCount + 1 : 1
        pendingControl = next.control

        if pendingCount >= Self.requiredConsecutiveCount {
            return accept(next)
        }
        return ExposureRecommendation(control: current.control, confidence: current.confidence, reasons: current.reasons,
                                      warnings: next.warnings, meter: next.meter, primaryWarning: next.primaryWarning)
    }

    private mutating func accept(_ recommendation: ExposureRecommendation) -> ExposureRecommendation {
        current = recommendation
        pendingControl = nil
        pendingCount = 0
        return recommendation
    }
}
