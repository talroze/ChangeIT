import Foundation
import CoreMotion
import WatchKit

/// Runs a timed calibration recording for either the shot (recoil) or the reload gesture.
///
/// Flow: `start(_:)` → 3-second countdown (one haptic tick per second) → one vibration, record
/// device motion for `recordDuration` → two vibrations, stop → analyse and save.
/// Results are published through `phase` for the animated ``CalibrationView``.
@MainActor
final class CalibrationManager: ObservableObject {

    enum Kind: String {
        case shot, reload

        var title: String { self == .shot ? "Shot" : "Magazine change" }
        var instruction: String {
            self == .shot ? "Fire one shot when you feel the buzz"
                          : "Do your magazine change when you feel the buzz"
        }
    }

    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case recording
        case success(String)
        case failure(String)
    }

    // MARK: - Published

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var kind: Kind = .shot
    /// 0...1 progress through the recording window.
    @Published private(set) var recordingProgress: Double = 0
    /// Live motion level for the meter: acceleration (g) for shots, tilt (rad) for reloads.
    @Published private(set) var liveLevel: Double = 0

    // MARK: - Constants

    static let countdownSeconds = 3
    static let recordDuration: TimeInterval = 2.5
    private static let minimumSamples = 10

    /// Shot analysis: below this nothing counts as recoil (g).
    static let minimumRecoil: Double = 1.5
    /// Reload analysis: the gesture must tilt the wrist at least this much (rad, ≈20°).
    static let minimumTilt: Double = 0.35

    // MARK: - Private State

    struct MotionSample {
        let magnitude: Double   // userAcceleration magnitude (g)
        let pitch: Double
        let roll: Double
        let yaw: Double
        let timestamp: TimeInterval
    }

    private var buffer: [MotionSample] = []
    private var motionManager: MotionManager?
    private var store: GestureModelStore?
    private var timer: Timer?
    private var recordStart: Date?
    private var neutral: (pitch: Double, roll: Double)?

    /// Called on the main thread after a calibration has been saved.
    var onSaved: (() -> Void)?

    // MARK: - Control

    func start(_ kind: Kind, motionManager: MotionManager, store: GestureModelStore) {
        cancel()
        self.kind = kind
        self.motionManager = motionManager
        self.store = store
        runCountdown(from: Self.countdownSeconds)
    }

    /// Stop anything in progress without saving.
    func cancel() {
        timer?.invalidate()
        timer = nil
        motionManager?.stopUpdates()
        buffer.removeAll()
        recordingProgress = 0
        liveLevel = 0
        neutral = nil
        phase = .idle
    }

    // MARK: - Countdown

    private func runCountdown(from n: Int) {
        guard n > 0 else {
            beginRecording()
            return
        }
        phase = .countdown(n)
        WKInterfaceDevice.current().play(.click)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.runCountdown(from: n - 1) }
        }
    }

    // MARK: - Recording

    private func beginRecording() {
        buffer.removeAll()
        recordingProgress = 0
        phase = .recording
        Buzzer.shared.tap(count: 1)
        recordStart = Date()

        #if targetEnvironment(simulator)
        // No motion hardware in the simulator: feed a synthetic gesture so the flow can be tested.
        feedSimulatedSamples()
        #else
        motionManager?.startUpdates { [weak self] motion in
            let a = motion.userAcceleration
            let sample = MotionSample(
                magnitude: sqrt(a.x * a.x + a.y * a.y + a.z * a.z),
                pitch: motion.attitude.pitch,
                roll: motion.attitude.roll,
                yaw: motion.attitude.yaw,
                timestamp: motion.timestamp
            )
            Task { @MainActor [weak self] in self?.injectSample(sample) }
        }
        #endif

        // Drive the progress ring and stop after the recording window.
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickRecording() }
        }
    }

    private func tickRecording() {
        guard let start = recordStart else { return }
        let elapsed = Date().timeIntervalSince(start)
        recordingProgress = min(1, elapsed / Self.recordDuration)
        if elapsed >= Self.recordDuration { finishRecording() }
    }

    private func finishRecording() {
        timer?.invalidate()
        timer = nil
        motionManager?.stopUpdates()
        Buzzer.shared.tap(count: 2)
        liveLevel = 0

        switch kind {
        case .shot: commitShot()
        case .reload: commitReload()
        }
    }

    /// Appends a sample (also used by tests and the simulator feed).
    func injectSample(_ sample: MotionSample) {
        guard phase == .recording else { return }
        if neutral == nil { neutral = (sample.pitch, sample.roll) }
        buffer.append(sample)
        switch kind {
        case .shot:
            liveLevel = sample.magnitude
        case .reload:
            let n = neutral!
            liveLevel = hypot(sample.pitch - n.pitch, sample.roll - n.roll)
        }
    }

    // MARK: - Analysis

    private func commitShot() {
        guard buffer.count >= Self.minimumSamples else {
            phase = .failure("No motion recorded — try again")
            return
        }
        guard let calibration = Self.analyseShot(buffer) else {
            phase = .failure("No recoil detected — fire during the recording")
            return
        }
        store?.saveShot(calibration)
        WKInterfaceDevice.current().play(.success)
        phase = .success(String(format: "Peak %.1f g → trigger at %.1f g", calibration.peakMagnitude, calibration.threshold))
        onSaved?()
    }

    private func commitReload() {
        guard buffer.count >= Self.minimumSamples else {
            phase = .failure("No motion recorded — try again")
            return
        }
        guard let (model, tilt) = Self.analyseReload(buffer) else {
            phase = .failure("Movement too small — make the full reload motion")
            return
        }
        store?.save(model)
        WKInterfaceDevice.current().play(.success)
        phase = .success("Reload pose saved (\(Int(tilt * 180 / .pi))° tilt)")
        onSaved?()
    }

    /// Finds recoil peaks (local maxima above `minimumRecoil`, ≥150 ms apart) and derives
    /// trigger levels from the strongest one. Returns nil if no recoil was found.
    static func analyseShot(_ samples: [MotionSample]) -> ShotCalibration? {
        var peaks: [Double] = []
        var lastPeakTime = -Double.infinity
        for i in 1..<max(1, samples.count - 1) {
            let m = samples[i].magnitude
            guard m >= minimumRecoil,
                  m >= samples[i - 1].magnitude, m >= samples[i + 1].magnitude else { continue }
            if samples[i].timestamp - lastPeakTime < ShotDetector.refractoryInterval {
                peaks[peaks.count - 1] = max(peaks[peaks.count - 1], m)
            } else {
                peaks.append(m)
                lastPeakTime = samples[i].timestamp
            }
        }
        guard let peak = peaks.max() else { return nil }
        // Trigger a bit above half the recorded recoil so weaker follow-up shots still count,
        // but never so low that ordinary arm movement does.
        let threshold = min(max(peak * 0.55, minimumRecoil), 6.0)
        let rearm = min(ShotDetector.rearmThreshold, threshold * 0.4)
        return ShotCalibration(peakMagnitude: peak, threshold: threshold, rearmThreshold: rearm,
                               peakCount: peaks.count, recordedAt: Date())
    }

    /// Uses the first samples as the neutral pose and the sample furthest from it (in pitch/roll)
    /// as the reload pose. Returns the model and the peak tilt (rad), or nil if the wrist barely moved.
    static func analyseReload(_ samples: [MotionSample]) -> (GestureModel, Double)? {
        let head = samples.prefix(10)
        let n0p = head.map(\.pitch).reduce(0, +) / Double(head.count)
        let n0r = head.map(\.roll).reduce(0, +) / Double(head.count)

        var peak = samples[0]
        var peakDeviation = 0.0
        for s in samples {
            let d = hypot(s.pitch - n0p, s.roll - n0r)
            if d > peakDeviation {
                peakDeviation = d
                peak = s
            }
        }
        guard peakDeviation >= minimumTilt else { return nil }
        // Accept poses within 40% of the calibrated swing (clamped to a sane range).
        let tolerance = min(max(peakDeviation * 0.4, 0.25), 0.8)
        let model = GestureModel(peakPitch: peak.pitch, peakRoll: peak.roll, peakYaw: peak.yaw,
                                 toleranceRadius: tolerance, sampleCount: samples.count, recordedAt: Date())
        return (model, peakDeviation)
    }

    // MARK: - Simulator

    #if targetEnvironment(simulator)
    private func feedSimulatedSamples() {
        let total = Int(Self.recordDuration * MotionManager.sampleRate)
        for i in 0..<total {
            let t = Double(i) / MotionManager.sampleRate
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.phase == .recording else { return }
                let shotSpike = abs(t - 1.0) < 0.03 ? 4.2 - abs(t - 1.0) * 40 : 0.05
                let tilt = self.kind == .reload ? sin(min(1, max(0, (t - 0.6) / 1.2)) * .pi) * 1.1 : 0
                self.injectSample(MotionSample(magnitude: self.kind == .shot ? shotSpike : 0.1,
                                               pitch: tilt, roll: tilt * 0.4, yaw: 0, timestamp: t))
            }
        }
    }
    #endif
}
