import Foundation
import WatchKit
import HealthKit

/// Keeps the app on screen and running while tracking, including with the wrist lowered.
///
/// Preferred: an `HKWorkoutSession` (Info.plist `WKBackgroundModes: workout-processing` + HealthKit
/// entitlement). While it runs, watchOS keeps the app frontmost — raising the wrist shows the app
/// instead of the watch face, the Always-On display shows it dimmed — and there is no time limit.
/// Nothing is written to Health: no workout builder is used, so ending the session saves nothing.
///
/// Fallback (Health access refused / unavailable, e.g. simulator): a `WKExtendedRuntimeSession`
/// of type `physical-therapy` — keeps motion running in the background for up to 1 hour, but the
/// app may drop back to the watch face.
final class SessionKeeper: NSObject, WKExtendedRuntimeSessionDelegate, HKWorkoutSessionDelegate {

    private static let healthStore: HKHealthStore? = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil

    private var workout: HKWorkoutSession?
    private var runtime: WKExtendedRuntimeSession?
    /// True between start() and stop(); guards async callbacks that arrive after stop().
    private var wanted = false

    /// Called on the main thread if the system ends the session (e.g. time limit reached).
    var onExpired: (() -> Void)?

    var isRunning: Bool { workout?.state == .running || runtime?.state == .running }
    /// True when the stay-on-screen workout mode is active (vs. the 1-hour background fallback).
    var isWorkoutMode: Bool { workout != nil }

    func start() {
        guard !wanted else { return }
        wanted = true
        guard let store = Self.healthStore else { startRuntime(); return }
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: nil) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.wanted else { return }
                if !self.startWorkout(store) { self.startRuntime() }
            }
        }
    }

    func stop() {
        wanted = false
        workout?.end()
        workout = nil
        runtime?.invalidate()
        runtime = nil
    }

    // MARK: - Workout session

    private func startWorkout(_ store: HKHealthStore) -> Bool {
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return false }
        let config = HKWorkoutConfiguration()
        config.activityType = .other
        config.locationType = .unknown
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: config)
            s.delegate = self
            s.startActivity(with: Date())
            workout = s
            return true
        } catch {
            return false
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.workout === workoutSession else { return }
            self.workout = nil
            if self.wanted { self.startRuntime() } // keep counting in the background at least
        }
    }

    // MARK: - Extended runtime fallback

    private func startRuntime() {
        guard runtime == nil || runtime?.state == .invalid else { return }
        let s = WKExtendedRuntimeSession()
        s.delegate = self
        s.start()
        runtime = s
    }

    func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {}

    func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        // Give the shooter a heads-up that background tracking is about to end.
        WKInterfaceDevice.current().play(.retry)
    }

    func extendedRuntimeSession(
        _ extendedRuntimeSession: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.runtime === extendedRuntimeSession else { return }
            self.runtime = nil
            if reason != .none && self.wanted { self.wanted = false; self.onExpired?() }
        }
    }
}
