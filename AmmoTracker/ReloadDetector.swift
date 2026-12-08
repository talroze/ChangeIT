import Foundation
import CoreMotion

/// Detects magazine reload gestures.
///
/// Two detection modes:
/// - **Calibrated**: compares the current `CMAttitude` against the peak attitude stored
///   in a ``GestureModel`` using Euclidean distance in (pitch, roll) space.
/// - **Default fallback**: triggers when `|pitch|` or `|roll|` exceeds π/2 (90°) from
///   the neutral position captured at tracking-start.
///
/// A 2-second refractory window prevents double-resets.
/// `onReloadDetected` is dispatched to the **main thread**.
final class ReloadDetector {

    // MARK: - Configuration

    static let reloadRefractory: TimeInterval = 2.0
    static let defaultTiltThreshold: Double = .pi / 2  // 90°

    // MARK: - State

    var gestureModel: GestureModel?

    /// Reference attitude captured when tracking begins, used by the default tilt fallback.
    private var neutralPitch: Double = 0
    private var neutralRoll: Double = 0
    /// True until the first sample after `reset()` has been captured as the neutral pose.
    private var needsNeutral = true

    private var lastReloadTime: Date = .distantPast

    // MARK: - Callback

    /// Called on the main thread each time a reload gesture is classified.
    var onReloadDetected: (() -> Void)?

    // MARK: - Setup

    /// Call when tracking starts: the next sample becomes the neutral reference pose.
    func reset() {
        needsNeutral = true
        lastReloadTime = .distantPast
    }

    /// Captures the neutral reference used by the default tilt fallback.
    func captureNeutralAttitude(_ motion: CMDeviceMotion) {
        neutralPitch = motion.attitude.pitch
        neutralRoll  = motion.attitude.roll
        needsNeutral = false
    }

    // MARK: - Processing

    /// Evaluate a single motion sample. Call this from the MotionManager handler.
    func process(_ motion: CMDeviceMotion) {
        if needsNeutral {
            captureNeutralAttitude(motion)
            return
        }
        let now = Date()
        guard !isRefractory(now: now) else { return }

        let triggered: Bool
        if let model = gestureModel {
            triggered = matchesModel(motion, model: model)
        } else {
            triggered = exceedsTiltThreshold(motion)
        }

        guard triggered else { return }
        lastReloadTime = now
        DispatchQueue.main.async { [weak self] in
            self?.onReloadDetected?()
        }
    }

    /// Test helper: directly trigger a reload event at the given timestamp.
    func triggerForTest(at timestamp: TimeInterval) {
        let simulatedDate = Date(timeIntervalSinceReferenceDate: timestamp)
        guard !isRefractory(now: simulatedDate) else { return }
        lastReloadTime = simulatedDate
        DispatchQueue.main.async { [weak self] in
            self?.onReloadDetected?()
        }
    }

    // MARK: - Helpers

    private func isRefractory(now: Date) -> Bool {
        now.timeIntervalSince(lastReloadTime) < Self.reloadRefractory
    }

    private func matchesModel(_ motion: CMDeviceMotion, model: GestureModel) -> Bool {
        // Yaw is ignored: it is a compass-like heading that depends on which way the shooter
        // faces, so the same reload motion would not match after turning.
        let dp = motion.attitude.pitch - model.peakPitch
        let dr = motion.attitude.roll  - model.peakRoll
        let distance = sqrt(dp * dp + dr * dr)
        return distance < model.toleranceRadius
    }

    private func exceedsTiltThreshold(_ motion: CMDeviceMotion) -> Bool {
        let pitchDelta = abs(motion.attitude.pitch - neutralPitch)
        let rollDelta  = abs(motion.attitude.roll  - neutralRoll)
        return pitchDelta > Self.defaultTiltThreshold || rollDelta > Self.defaultTiltThreshold
    }
}
