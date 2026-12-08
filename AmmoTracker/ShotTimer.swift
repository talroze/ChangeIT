import Foundation
import AVFoundation
import WatchKit

/// Microphone shot timer: waits for the range buzzer (or a manual start), then timestamps every
/// shot until 20 s pass without one or the shooter stops it.
@MainActor
final class ShotTimer: ObservableObject {

    enum State: Equatable {
        case idle
        case waitingForBuzzer
        case running
        case finished
    }

    // MARK: - Published

    @Published private(set) var state: State = .idle
    /// Shot times (s) after the start, for the live view.
    @Published private(set) var shots: [Double] = []
    /// Seconds since the start, for the live clock.
    @Published private(set) var elapsed: Double = 0
    /// Seconds until the quiet auto-stop.
    @Published private(set) var quietRemaining: Double = ShotTimer.silenceTimeout
    @Published private(set) var sessions: [TimerSession]
    @Published var errorMessage: String?

    var lastSession: TimerSession? { sessions.first }

    // MARK: - Constants

    static let silenceTimeout: TimeInterval = 20
    /// Give up listening for the buzzer after this long (saves battery).
    static let buzzerWaitTimeout: TimeInterval = 180

    // MARK: - Private

    private let store = TimerSessionStore()
    private let sessionKeeper = SessionKeeper()
    private let engine = AVAudioEngine()
    private var detector: ShotAudioDetector?
    private var uiTimer: Timer?
    private var startedByBuzzer = false
    /// Detector time (s) of t = 0 and of the last activity (start or shot).
    private var startTime: Double = 0
    private var lastActivity: Double = 0
    private var armedAt: Double = 0

    init() {
        sessions = store.load()
        PhoneSync.shared.activate()
    }

    // MARK: - Control

    /// Listen for the buzzer; timing starts when it sounds.
    func arm() {
        startListening { [weak self] in
            guard let self, let d = self.detector else { return }
            self.armedAt = d.currentTime
            d.listenForBuzzer = true
            d.listenForShots = false
            self.state = .waitingForBuzzer
        }
    }

    /// Start timing immediately (dry fire / no buzzer).
    func startNow() {
        startListening { [weak self] in
            guard let self, let d = self.detector else { return }
            WKInterfaceDevice.current().play(.start)
            self.begin(at: d.currentTime, byBuzzer: false)
        }
    }

    /// Stop timing (button / double-tap) and save the run if any shots were heard.
    func stop() {
        switch state {
        case .running: finish()
        case .waitingForBuzzer: teardown(); state = .idle
        default: break
        }
    }

    func dismissResult() {
        if state == .finished { state = .idle }
    }

    func delete(_ session: TimerSession) {
        sessions = store.delete(id: session.id)
    }

    // MARK: - Audio

    private func startListening(then ready: @escaping () -> Void) {
        guard state == .idle || state == .finished else { return }
        errorMessage = nil
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.errorMessage = "Microphone access is off. Enable it in Settings → Privacy → Microphone."
                    return
                }
                do {
                    try self.startEngine()
                    ready()
                } catch {
                    self.errorMessage = "Can't start the microphone (\(error.localizedDescription))"
                    self.teardown()
                }
            }
        }
    }

    private func startEngine() throws {
        let session = AVAudioSession.sharedInstance()
        // .measurement turns off automatic gain control so bangs keep their true shape.
        try session.setCategory(.playAndRecord, mode: .measurement, options: [])
        try session.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let d = ShotAudioDetector(sampleRate: format.sampleRate)
        d.onEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        detector = d
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            guard let channel = buffer.floatChannelData?[0] else { return }
            d.process(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
        engine.prepare()
        try engine.start()
        sessionKeeper.start()

        uiTimer?.invalidate()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func teardown() {
        uiTimer?.invalidate()
        uiTimer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        detector = nil
        sessionKeeper.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Events

    private func handle(_ event: ShotAudioDetector.Event) {
        switch event.kind {
        case .buzzer:
            guard state == .waitingForBuzzer else { return }
            WKInterfaceDevice.current().play(.start)
            begin(at: event.time, byBuzzer: true)
        case .shot:
            guard state == .running, event.time >= startTime else { return }
            shots.append(event.time - startTime)
            lastActivity = event.time
        }
    }

    private func begin(at time: Double, byBuzzer: Bool) {
        startTime = time
        lastActivity = time
        startedByBuzzer = byBuzzer
        shots = []
        elapsed = 0
        quietRemaining = Self.silenceTimeout
        detector?.listenForBuzzer = false
        detector?.listenForShots = true
        state = .running
    }

    private func tick() {
        guard let d = detector else { return }
        let now = d.currentTime
        switch state {
        case .running:
            elapsed = now - startTime
            quietRemaining = max(0, Self.silenceTimeout - (now - lastActivity))
            if quietRemaining <= 0 { finish() }
        case .waitingForBuzzer:
            if now - armedAt > Self.buzzerWaitTimeout {
                teardown()
                state = .idle
                errorMessage = "No buzzer heard — timer disarmed"
            }
        default:
            break
        }
    }

    private func finish() {
        teardown()
        WKInterfaceDevice.current().play(.stop)
        if !shots.isEmpty {
            let session = TimerSession(startedByBuzzer: startedByBuzzer, shotTimes: shots)
            sessions = store.add(session)
            PhoneSync.shared.send(session)
        }
        state = .finished
    }

    // MARK: - Simulator

    #if targetEnvironment(simulator)
    /// Simulator has no useful microphone input: fake a buzzer-started run with a few shots.
    func simulateRun() {
        begin(at: 0, byBuzzer: true)
        let times = [1.12, 1.38, 1.61, 1.85, 2.42, 2.66]
        for t in times {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.state == .running else { return }
                self.shots.append(t)
                self.elapsed = t
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            guard let self, self.state == .running else { return }
            self.finish()
        }
    }
    #endif
}
