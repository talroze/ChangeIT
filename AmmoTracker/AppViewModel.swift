import Foundation
import SwiftUI
import CoreMotion

/// Central observable coordinator for AmmoTracker Watch.
///
/// Owns and wires together `MotionManager`, `ShotDetector`, `ReloadDetector`,
/// `AlertCoordinator`, and `GestureModelStore`.
/// All mutation of `@Published` properties happens on the main thread.
@MainActor
final class AppViewModel: ObservableObject {

    // MARK: - Published State

    @Published private(set) var magazineSize: Int
    @Published private(set) var roundCounter: Int = 0
    @Published private(set) var appMode: AppMode = .setup
    @Published private(set) var zoomAnimationToken: Int = 0
    @Published private(set) var motionPermissionDenied: Bool = false

    // MARK: - Derived Computed (also Published-like via view recompute)

    var isPlusEnabled: Bool { magazineSize < 99 }
    var isMinusEnabled: Bool { magazineSize > 1 }
    var counterColor: Color { roundCounter <= 1 ? .red : .white }

    /// Fraction of the magazine remaining, for the tracking ring (0...1).
    var remainingFraction: Double {
        magazineSize > 0 ? Double(roundCounter) / Double(magazineSize) : 0
    }

    // MARK: - Sub-components

    let motionManager: MotionManager
    private let shotDetector: ShotDetector
    private let reloadDetector: ReloadDetector
    private let flickDetector = WristFlickDetector()
    private let alertCoordinator: AlertCoordinator
    private let sessionKeeper = SessionKeeper()
    let gestureModelStore: GestureModelStore

    // MARK: - UserDefaults Keys

    private static let magazineSizeKey = "ammotracker.magazineSize"
    /// Whether a wrist flick counts as a magazine change (default on).
    static let flickReloadKey = "ammotracker.flickReload"
    nonisolated static var flickReloadEnabled: Bool {
        get { UserDefaults.standard.object(forKey: flickReloadKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: flickReloadKey) }
    }

    // MARK: - Init

    init(
        motionManager: MotionManager = MotionManager(),
        shotDetector: ShotDetector = ShotDetector(),
        reloadDetector: ReloadDetector = ReloadDetector(),
        alertCoordinator: AlertCoordinator = AlertCoordinator(),
        gestureModelStore: GestureModelStore = GestureModelStore()
    ) {
        self.motionManager = motionManager
        self.shotDetector = shotDetector
        self.reloadDetector = reloadDetector
        self.alertCoordinator = alertCoordinator
        self.gestureModelStore = gestureModelStore

        // Restore persisted magazine size (default 10 if first launch)
        let stored = UserDefaults.standard.integer(forKey: Self.magazineSizeKey)
        self.magazineSize = (stored >= 1 && stored <= 99) ? stored : 10
        self.roundCounter = self.magazineSize

        // Load persisted calibrations into the detectors
        reloadCalibrations()

        // Wire detector callbacks
        shotDetector.onShotDetected = { [weak self] in
            self?.recordShot()
        }
        reloadDetector.onReloadDetected = { [weak self] in
            self?.recordReload()
        }
        flickDetector.onFlickDetected = { [weak self] in
            self?.recordReload()
        }
        sessionKeeper.onExpired = { [weak self] in
            // Background time ran out; stop cleanly rather than silently missing shots.
            self?.tapStop()
        }

        #if DEBUG
        // Screenshot/testing aid: launch with `-demoTracking <rounds>` to open tracking mode
        // directly (no motion, no permission prompt).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-demoTracking"), i + 1 < args.count, let n = Int(args[i + 1]) {
            appMode = .tracking
            roundCounter = min(max(n, 0), magazineSize)
        }
        #endif
    }

    // MARK: - Magazine Size Adjustments

    func incrementMagazineSize() {
        guard magazineSize < 99 else { return }
        magazineSize += 1
        persistMagazineSize()
        triggerZoom()
    }

    func decrementMagazineSize() {
        guard magazineSize > 1 else { return }
        magazineSize -= 1
        persistMagazineSize()
        triggerZoom()
    }

    /// Used for Digital Crown binding — clamps the value to [1, 99].
    func setMagazineSize(_ value: Int) {
        let clamped = min(max(value, 1), 99)
        guard clamped != magazineSize else { return }
        magazineSize = clamped
        persistMagazineSize()
        triggerZoom()
    }

    // MARK: - Calibration

    /// Re-read saved shot/reload calibrations into the detectors (call after calibrating).
    func reloadCalibrations() {
        reloadDetector.gestureModel = gestureModelStore.load()
        shotDetector.apply(gestureModelStore.loadShot())
        flickDetector.isEnabled = Self.flickReloadEnabled
    }

    // MARK: - Session Control

    /// Transitions from setup → tracking. Requests motion permission first.
    func tapSet() {
        guard appMode == .setup else { return }
        motionManager.requestAuthorization { [weak self] granted in
            guard let self else { return }
            if granted {
                self.motionPermissionDenied = false
                self.startTracking()
            } else {
                self.motionPermissionDenied = true
            }
        }
    }

    /// Transitions from tracking → setup, stopping all motion processing.
    func tapStop() {
        guard appMode == .tracking else { return }
        motionManager.stopUpdates()
        sessionKeeper.stop()
        appMode = .setup
    }

    /// Manual magazine reload — resets counter and delivers success haptic.
    func tapManualReload() {
        roundCounter = magazineSize
        triggerZoom()
        alertCoordinator.manualReloadAlert()
    }

    // MARK: - Detection Callbacks (called on main thread by detectors)

    func recordShot() {
        guard appMode == .tracking, roundCounter > 0 else { return }
        roundCounter -= 1
        flickDetector.noteShot()
        triggerZoom()
        alertCoordinator.shotAlert(counter: roundCounter)
    }

    func recordReload() {
        guard appMode == .tracking else { return }
        roundCounter = magazineSize
        triggerZoom()
        alertCoordinator.reloadAlert()
    }

    // MARK: - Test Helpers

    /// Directly set roundCounter — for unit testing only.
    func setRoundCounterForTest(_ value: Int) {
        roundCounter = value
    }

    // MARK: - Private Helpers

    private func startTracking() {
        roundCounter = magazineSize
        appMode = .tracking
        triggerZoom()

        sessionKeeper.start()

        let shot = shotDetector
        let reload = reloadDetector
        let flick = flickDetector
        reloadCalibrations()
        shot.reset()
        reload.reset()
        flick.reset()
        motionManager.startUpdates { motion in
            shot.process(motion)
            reload.process(motion)
            flick.process(motion)
        }
    }

    private func triggerZoom() {
        zoomAnimationToken += 1
    }

    private func persistMagazineSize() {
        UserDefaults.standard.set(magazineSize, forKey: Self.magazineSizeKey)
    }
}
