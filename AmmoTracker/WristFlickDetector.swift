import Foundation
import CoreMotion

/// Detects a wrist flick — a quick twist of the forearm away and straight back — as a
/// "magazine changed" signal.
///
/// The watch's X axis runs along the forearm (9 → 3 o'clock), so a forearm twist shows up as a
/// burst of `rotationRate.x`. A flick is classified when:
/// 1. the twist rate exceeds `spinThreshold` mostly about X (not a general arm swing), then
/// 2. within `returnWindow` it reverses direction past `returnFraction × spinThreshold`, and
/// 3. no recoil-sized acceleration (`maxAcceleration`) happened during the flick, and no shot
///    was counted in the last `afterShotQuiet` seconds — recoil also rotates the wrist.
///
/// Thresholds are first guesses from wrist-flick recordings in the literature and need
/// real-device tuning, like the shot threshold did.
final class WristFlickDetector {

    // MARK: - Configuration

    static let spinThreshold: Double = 5.0      // rad/s about the forearm axis (~290°/s)
    static let returnFraction: Double = 0.6     // return twist must reach 60 % of the threshold
    static let dominance: Double = 1.3          // |x| must beat the other two axes by this factor
    static let returnWindow: TimeInterval = 0.45
    static let maxAcceleration: Double = 2.0    // g; recoil spikes are 2.5 g and up
    static let afterShotQuiet: TimeInterval = 0.6
    static let refractory: TimeInterval = 1.5

    // MARK: - State

    var isEnabled = true
    private var firstSign: Double = 0
    private var firstTime: TimeInterval = -.infinity
    private var peakAccel: Double = 0
    private var lastFlick: TimeInterval = -.infinity
    private let lock = NSLock()
    private var lastShot: TimeInterval = -.infinity

    /// Called on the main thread for each detected flick.
    var onFlickDetected: (() -> Void)?

    func reset() {
        firstSign = 0
        firstTime = -.infinity
        peakAccel = 0
        lastFlick = -.infinity
    }

    /// Tell the detector a shot was just counted (call from any thread).
    func noteShot(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        lock.lock(); lastShot = time; lock.unlock()
    }

    // MARK: - Processing

    func process(_ motion: CMDeviceMotion) {
        let r = motion.rotationRate, a = motion.userAcceleration
        process(spin: r.x, other: max(abs(r.y), abs(r.z)),
                accel: sqrt(a.x * a.x + a.y * a.y + a.z * a.z), at: motion.timestamp)
    }

    /// Core detection on one sample: forearm twist rate (rad/s), largest other-axis rate,
    /// user-acceleration magnitude (g) and timestamp (s, same clock as `systemUptime`). Testable.
    /// Returns true when a flick was classified on this sample.
    @discardableResult
    func process(spin: Double, other: Double, accel: Double, at t: TimeInterval) -> Bool {
        guard isEnabled else { return false }
        lock.lock(); let shot = lastShot; lock.unlock()

        if firstSign != 0 {
            peakAccel = max(peakAccel, accel)
            if t - firstTime > Self.returnWindow || peakAccel > Self.maxAcceleration {
                firstSign = 0                       // too slow, or it was recoil
            } else if spin * firstSign < -Self.returnFraction * Self.spinThreshold {
                firstSign = 0
                guard t - lastFlick >= Self.refractory, t - shot >= Self.afterShotQuiet else { return false }
                lastFlick = t
                DispatchQueue.main.async { [weak self] in self?.onFlickDetected?() }
                return true
            }
            return false
        }

        if abs(spin) > Self.spinThreshold, abs(spin) > Self.dominance * other,
           accel <= Self.maxAcceleration, t - shot >= Self.afterShotQuiet {
            firstSign = spin > 0 ? 1 : -1
            firstTime = t
            peakAccel = accel
        }
        return false
    }
}
