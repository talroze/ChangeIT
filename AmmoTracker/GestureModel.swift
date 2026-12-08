import Foundation

// MARK: - GestureModel

/// Motion signature recorded during calibration and used by ``ReloadDetector`` for matching.
///
/// Serialised to JSON via ``GestureModelStore`` and persisted in `UserDefaults`.
/// Satisfies Requirements 7.4 (persistent Gesture_Model) and 6.2 (reload detection matching).
struct GestureModel: Codable, Equatable {
    /// Peak attitude pitch captured during calibration (radians).
    let peakPitch: Double

    /// Peak attitude roll captured during calibration (radians).
    let peakRoll: Double

    /// Peak attitude yaw captured during calibration (radians).
    let peakYaw: Double

    /// Euclidean tolerance radius in attitude space (radians).
    /// A motion sample whose attitude distance from the peak is less than this value is
    /// classified as a reload gesture.
    let toleranceRadius: Double

    /// Number of motion samples used to build this model (minimum 10 per Requirement 7.5).
    let sampleCount: Int

    /// Timestamp at which this model was recorded.
    let recordedAt: Date
}

// MARK: - ShotCalibration

/// Personal recoil profile recorded during shot calibration and applied to ``ShotDetector``.
struct ShotCalibration: Codable, Equatable {
    /// Strongest userAcceleration magnitude seen during the recording (g).
    let peakMagnitude: Double

    /// Magnitude (g) above which a sample counts as a shot.
    let threshold: Double

    /// Magnitude (g) the signal must fall below before the next shot can count.
    let rearmThreshold: Double

    /// Number of recoil peaks found in the recording.
    let peakCount: Int

    let recordedAt: Date
}

// MARK: - SwiftCheck Arbitrary (stub — fill in when SwiftCheck is added as a dependency)
// extension GestureModel: Arbitrary { ... }
