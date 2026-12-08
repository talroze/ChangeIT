import Foundation
import CoreMotion
import Combine

/// Thin wrapper around `CMMotionManager` that streams `CMDeviceMotion` at 100 Hz.
/// All detection logic (shot, reload) is handled by dedicated detector classes.
/// Motion updates are delivered on a private serial `OperationQueue` — callers that
/// need to update UI must dispatch back to `.main` themselves.
final class MotionManager: ObservableObject {

    // MARK: - Published

    @Published private(set) var authorizationStatus: CMAuthorizationStatus = .notDetermined

    // MARK: - Private

    private let cmManager = CMMotionManager()
    private let motionQueue = OperationQueue()

    // MARK: - Init

    init() {
        motionQueue.name = "com.ammotracker.motionQueue"
        motionQueue.maxConcurrentOperationCount = 1
        refreshAuthorizationStatus()
    }

    // MARK: - Public API

    /// Whether the device supports motion updates.
    var isAvailable: Bool { cmManager.isDeviceMotionAvailable }

    /// Request CoreMotion permission. Calls `completion` on the main thread with `true`
    /// if access was granted or is already authorised.
    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        // CMMotionManager does not have an explicit authorization API; permission is
        // implicitly granted the first time startDeviceMotionUpdates is called.
        // On watchOS, CMMotionActivityManager.authorizationStatus() gates motion access.
        let status = CMMotionActivityManager.authorizationStatus()
        DispatchQueue.main.async {
            switch status {
            case .authorized:
                self.authorizationStatus = .authorized
                completion(true)
            case .denied, .restricted:
                self.authorizationStatus = .denied
                completion(false)
            case .notDetermined:
                // Trigger the permission dialog by starting a brief motion activity query
                let activityManager = CMMotionActivityManager()
                activityManager.queryActivityStarting(from: Date(), to: Date(), to: .main) { _, _ in
                    self.refreshAuthorizationStatus()
                    let granted = CMMotionActivityManager.authorizationStatus() == .authorized
                    completion(granted)
                }
            @unknown default:
                completion(false)
            }
        }
    }

    /// Re-reads the current authorization status from the system (call on foreground activation).
    func refreshAuthorizationStatus() {
        let status = CMMotionActivityManager.authorizationStatus()
        DispatchQueue.main.async {
            switch status {
            case .authorized:
                self.authorizationStatus = .authorized
            case .denied, .restricted:
                self.authorizationStatus = .denied
            case .notDetermined:
                self.authorizationStatus = .notDetermined
            @unknown default:
                break
            }
        }
    }

    /// Device-motion sample rate. 100 Hz is the CMMotionManager maximum on watchOS; recoil
    /// spikes are only ~10–30 ms wide, so 50 Hz can step right over them.
    static let sampleRate: Double = 100

    /// Start streaming `CMDeviceMotion` at `sampleRate`. The `handler` is called on a private
    /// serial queue — **not** the main thread.
    func startUpdates(handler: @escaping (CMDeviceMotion) -> Void) {
        guard isAvailable else { return }
        cmManager.deviceMotionUpdateInterval = 1.0 / Self.sampleRate
        cmManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, error in
            guard self != nil, let motion = motion, error == nil else { return }
            handler(motion)
        }
    }

    /// Stop streaming motion data immediately.
    func stopUpdates() {
        cmManager.stopDeviceMotionUpdates()
    }
}
