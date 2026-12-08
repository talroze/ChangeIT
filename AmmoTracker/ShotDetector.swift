import Foundation
import CoreMotion

/// Detects fired shots by measuring the magnitude of `CMDeviceMotion.userAcceleration`.
///
/// A shot is classified on the **rising edge** of a spike: the magnitude must climb above
/// `accelerationThreshold` after having dropped below `rearmThreshold`. This counts one shot
/// per recoil impulse even when the spike spans several samples, while still allowing fast
/// follow-up shots (competition splits are ~0.15–0.25 s).
///
/// - All detection happens on whichever queue `process(_:)` is called from (the motion queue).
/// - `onShotDetected` is dispatched to the **main thread** before being called.
final class ShotDetector {

    // MARK: - Configuration

    /// Default acceleration magnitude threshold in g-units (1 g ≈ 9.81 m/s²), used until the
    /// shot calibration has been recorded.
    static let accelerationThreshold: Double = 2.5

    /// Default level the signal must fall below before another spike can count (hysteresis).
    static let rearmThreshold: Double = 1.0

    /// Minimum time between two consecutive shot classifications.
    static let refractoryInterval: TimeInterval = 0.15

    /// Active thresholds — defaults, or the values from ``ShotCalibration``.
    private(set) var threshold: Double = ShotDetector.accelerationThreshold
    private(set) var rearm: Double = ShotDetector.rearmThreshold

    // MARK: - State

    private var lastShotTime: TimeInterval = -.infinity
    private var armed = true

    // MARK: - Callback

    /// Called on the main thread each time a shot is classified.
    var onShotDetected: (() -> Void)?

    // MARK: - Processing

    /// Use a recorded calibration, or `nil` to go back to the defaults.
    func apply(_ calibration: ShotCalibration?) {
        threshold = calibration?.threshold ?? Self.accelerationThreshold
        rearm = calibration?.rearmThreshold ?? Self.rearmThreshold
    }

    /// Clears edge/refractory state; call when tracking starts.
    func reset() {
        lastShotTime = -.infinity
        armed = true
    }

    /// Evaluate a single motion sample. Call this from the MotionManager handler.
    func process(_ motion: CMDeviceMotion) {
        process(magnitude: magnitude(motion.userAcceleration), at: motion.timestamp)
    }

    /// Core detection on a precomputed magnitude (g) and sample timestamp (s). Testable.
    func process(magnitude mag: Double, at timestamp: TimeInterval) {
        if mag < rearm {
            armed = true
            return
        }
        guard armed, mag > threshold,
              timestamp - lastShotTime >= Self.refractoryInterval else { return }
        armed = false
        lastShotTime = timestamp
        DispatchQueue.main.async { [weak self] in
            self?.onShotDetected?()
        }
    }

    // MARK: - Helpers

    private func magnitude(_ v: CMAcceleration) -> Double {
        sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
    }
}
