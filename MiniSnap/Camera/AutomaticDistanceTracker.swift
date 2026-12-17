import Foundation

/// 短暂丢失深度时保留上次读数；超时后清空，避免用旧距离推荐错误的镜头环档位。
nonisolated struct AutomaticDistanceTracker {
    static let readingLifetime: TimeInterval = 1.5

    private var lastReading: (distance: Double, time: Date)?

    mutating func update(reading: Double?, at time: Date) -> Double? {
        if let reading {
            lastReading = (reading, time)
        } else if let lastReading, time.timeIntervalSince(lastReading.time) > Self.readingLifetime {
            self.lastReading = nil
        }

        return lastReading?.distance
    }
}
