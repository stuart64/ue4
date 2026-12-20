import CoreMotion
import SwiftUI

/// Follows how the phone is tilted so the light on the aluminium and the glass can move with it.
/// `tilt` runs about -1…1 on each axis: x is left/right, y is towards/away from you,
/// measured from the way people usually hold a phone (leant back about 40°).
@MainActor
final class MotionLight: ObservableObject {
    @Published private(set) var tilt = CGPoint.zero
    /// Called with 0…1 when the phone is moved sharply.
    var onJolt: ((Double) -> Void)?
    private let manager = CMMotionManager()
    private var lastJolt = Date.distantPast

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let g = motion.gravity
            // A sharp movement (beyond about 1.1 g of the phone's own acceleration) jolts the tape.
            let a = motion.userAcceleration
            let jerk = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
            if jerk > 1.1, Date().timeIntervalSince(self.lastJolt) > 0.8 {
                self.lastJolt = Date()
                self.onJolt?(min(1, (jerk - 1.1) / 1.5 + 0.4))
            }
            let target = CGPoint(x: max(-1.2, min(1.2, g.x * 3)),
                                 y: max(-1.2, min(1.2, (g.z + 0.64) * 3.2)))
            // Ease towards the target so the highlight glides rather than jitters.
            let k = 0.3
            let next = CGPoint(x: self.tilt.x + (target.x - self.tilt.x) * k,
                               y: self.tilt.y + (target.y - self.tilt.y) * k)
            if abs(next.x - self.tilt.x) > 0.002 || abs(next.y - self.tilt.y) > 0.002 { self.tilt = next }
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }
}
