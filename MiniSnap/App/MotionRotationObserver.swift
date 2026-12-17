import Combine
import CoreMotion
import SwiftUI

final class MotionRotationObserver: ObservableObject {
    @Published private(set) var rotationAngle: Angle = .zero

    private let motionManager = CMMotionManager()

    func start() {
        guard motionManager.isDeviceMotionAvailable else {
            return
        }

        motionManager.deviceMotionUpdateInterval = 0.2
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let gravity = motion?.gravity else {
                return
            }

            guard let self, let angle = Self.angle(forGravityX: gravity.x, y: gravity.y), angle != self.rotationAngle else {
                return
            }

            self.rotationAngle = angle
        }
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
    }

    // 手机接近平放时 x、y 都很小，方向不可靠，返回 nil 以保持上次方向
    static func angle(forGravityX x: Double, y: Double) -> Angle? {
        guard max(abs(x), abs(y)) > 0.5 else {
            return nil
        }

        if abs(x) > abs(y) {
            return .degrees(x > 0 ? -90 : 90)
        }

        return .degrees(y > 0 ? 180 : 0)
    }
}
