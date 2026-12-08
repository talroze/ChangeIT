import Foundation
import WatchKit

/// Centralises all user feedback for the app. Feedback is vibration only — no audio.
///
/// All methods MUST be called on the **main thread**.
final class AlertCoordinator {

    // MARK: - Low-ammo pattern

    /// How long the watch vibrates when the magazine is about to run out.
    static let lowAmmoDuration: TimeInterval = 3.0

    // MARK: - Public Interface

    /// Called on every shot classification.
    /// - Delivers `.click` haptic for counter > 1.
    /// - Vibrates continuously for 3 s at counter == 1 (last round in the magazine).
    func shotAlert(counter: Int) {
        if counter == 1 {
            lowAmmoAlert()
        } else if counter > 1 {
            WKInterfaceDevice.current().play(.click)
        }
        // counter == 0: no alert
    }

    /// Last round: vibrate for 3 seconds so it is felt mid-stage.
    func lowAmmoAlert() {
        Buzzer.shared.vibrate(for: Self.lowAmmoDuration)
    }

    /// Called when the counter resets via automatic reload detection.
    func reloadAlert() {
        Buzzer.shared.stop()
        WKInterfaceDevice.current().play(.success)
    }

    /// Called when the user taps the manual RELOAD button.
    func manualReloadAlert() {
        Buzzer.shared.stop()
        WKInterfaceDevice.current().play(.success)
    }
}

/// Haptic-only cues (replaces the old speaker beeps). Main thread only.
final class Buzzer {
    static let shared = Buzzer()
    private init() {}

    /// Bumped on every new pattern / stop, so a pending pattern stops itself.
    private var generation = 0

    /// `count` distinct taps, `spacing` seconds apart (calibration start/stop cues).
    func tap(count: Int, spacing: TimeInterval = 0.35) {
        generation += 1
        let gen = generation
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * spacing) { [weak self] in
                guard self?.generation == gen else { return }
                WKInterfaceDevice.current().play(.directionUp)
            }
        }
    }

    /// Back-to-back strong pulses for roughly `duration` seconds — watchOS has no
    /// continuous-vibration API, so this chains the strongest system haptic.
    func vibrate(for duration: TimeInterval, pulseInterval: TimeInterval = 0.5) {
        generation += 1
        let gen = generation
        let pulses = max(1, Int((duration / pulseInterval).rounded()))
        for i in 0..<pulses {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * pulseInterval) { [weak self] in
                guard self?.generation == gen else { return }
                WKInterfaceDevice.current().play(.failure)
            }
        }
    }

    /// Cancel any pattern still in progress.
    func stop() { generation += 1 }
}
