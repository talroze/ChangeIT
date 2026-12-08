import Foundation
import WatchConnectivity

/// Sends finished shot-timer sessions to the iPhone app. `transferUserInfo` queues delivery,
/// so sessions arrive even if the phone app isn't running at the time.
final class PhoneSync: NSObject, WCSessionDelegate {
    static let shared = PhoneSync()
    static let sessionKey = "timerSession"

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ session: TimerSession) {
        guard WCSession.isSupported(),
              let data = try? JSONEncoder().encode(session) else { return }
        WCSession.default.transferUserInfo([Self.sessionKey: data])
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {}
}
