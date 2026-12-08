import Foundation
import Accelerate

/// Real-time microphone analysis for the shot timer. Not tied to any audio API so it can be
/// fed synthetic samples in tests; ``ShotTimer`` feeds it from an AVAudioEngine input tap.
///
/// - **Buzzer**: a loud, steady tone. Detected with an FFT: a dominant peak between 1.5 and
///   5 kHz holding most of the energy, stable in pitch for ≥ 150 ms. The reported time is the
///   start of the tone.
/// - **Shot**: an impulsive bang. Detected on 5 ms hops when the level jumps far above the
///   running background and the waveform peaks near full scale.
///
/// `process` runs on the audio thread; events are delivered on that thread too.
final class ShotAudioDetector {

    struct Event: Equatable {
        enum Kind { case buzzer, shot }
        let kind: Kind
        /// Seconds since the detector started (sample-accurate).
        let time: Double
    }

    // MARK: - Tuning (adjust after real-range testing)

    static let buzzerMinFrequency: Double = 1500
    static let buzzerMaxFrequency: Double = 5000
    /// Fraction of energy (300 Hz–8 kHz) that must sit in the peak ±2 bins.
    static let buzzerTonality: Float = 0.45
    static let buzzerMinRMS: Float = 0.02
    static let buzzerMinDuration: Double = 0.15

    static let shotHop: Double = 0.005
    /// Level must exceed this many times the background…
    static let shotJumpRatio: Float = 6
    /// …and at least this absolute RMS / peak (gunshots clip the mic).
    static let shotMinRMS: Float = 0.08
    static let shotMinPeak: Float = 0.4
    /// Ignore echoes/bounce right after a shot; fastest real splits are ~0.1 s.
    static let shotRefractory: Double = 0.07

    // MARK: - Configuration (set from the main thread)

    private let lock = NSLock()
    private var _listenForBuzzer = false
    private var _listenForShots = false

    var listenForBuzzer: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _listenForBuzzer }
        set { lock.lock(); _listenForBuzzer = newValue; lock.unlock() }
    }
    var listenForShots: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _listenForShots }
        set { lock.lock(); _listenForShots = newValue; lock.unlock() }
    }

    /// Called on the audio thread.
    var onEvent: ((Event) -> Void)?

    // MARK: - State

    let sampleRate: Double
    private var samplesSeen: Int = 0
    private var _currentTime: Double = 0

    /// Seconds of audio processed so far (thread-safe).
    var currentTime: Double { lock.lock(); defer { lock.unlock() }; return _currentTime }

    // shot
    private let hopSize: Int
    private var background: Float = 0.005
    private var lastShotTime = -Double.infinity

    // buzzer / FFT
    private let fftSize = 1024
    private let log2n: vDSP_Length = 10
    private let fftSetup: FFTSetup
    private var window: [Float]
    private var fftInput: [Float] = []
    private var fftInputStart = 0          // sample index of fftInput[0]
    private var real: [Float]
    private var imag: [Float]
    private var mags: [Float]
    private var tonalRun = 0
    private var tonalRunStart = 0.0
    private var tonalRunFrequency = 0.0
    /// True while the most recent FFT window was tonal (suppresses shot detection on the buzzer).
    private var toneActive = false
    private var toneEndTime = -Double.infinity

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        hopSize = max(32, Int(sampleRate * Self.shotHop))
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        real = [Float](repeating: 0, count: fftSize / 2)
        imag = [Float](repeating: 0, count: fftSize / 2)
        mags = [Float](repeating: 0, count: fftSize / 2)
        fftInput.reserveCapacity(fftSize * 2)
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    /// Feed mono samples (-1…1).
    func process(_ samples: UnsafeBufferPointer<Float>) {
        guard let base = samples.baseAddress, samples.count > 0 else { return }

        // Buzzer analysis (non-overlapping FFT windows).
        fftInput.append(contentsOf: samples)
        while fftInput.count >= fftSize {
            analyseWindow(Array(fftInput.prefix(fftSize)), startSample: fftInputStart)
            fftInput.removeFirst(fftSize)
            fftInputStart += fftSize
        }

        // Shot analysis on short hops.
        var i = 0
        while i < samples.count {
            let n = min(hopSize, samples.count - i)
            var rms: Float = 0
            var peak: Float = 0
            vDSP_rmsqv(base + i, 1, &rms, vDSP_Length(n))
            vDSP_maxmgv(base + i, 1, &peak, vDSP_Length(n))
            analyseHop(rms: rms, peak: peak, time: Double(samplesSeen + i) / sampleRate)
            i += n
        }

        samplesSeen += samples.count
        lock.lock(); _currentTime = Double(samplesSeen) / sampleRate; lock.unlock()
    }

    // MARK: - Shot

    private func analyseHop(rms: Float, peak: Float, time: Double) {
        let isBang = rms > max(Self.shotMinRMS, background * Self.shotJumpRatio) && peak > Self.shotMinPeak
        // Don't mistake the buzzer itself (or its tail) for a shot.
        let blanked = toneActive || time - toneEndTime < 0.05
        if isBang, !blanked, listenForShots, time - lastShotTime >= Self.shotRefractory {
            lastShotTime = time
            onEvent?(Event(kind: .shot, time: time))
        }
        // Track the background level slowly; don't let bangs pull it up much.
        let target = isBang ? min(rms, background * 2) : rms
        background = max(0.002, background * 0.99 + target * 0.01)
    }

    // MARK: - Buzzer

    private func analyseWindow(_ frame: [Float], startSample: Int) {
        let n = fftSize
        var rms: Float = 0
        vDSP_rmsqv(frame, 1, &rms, vDSP_Length(n))

        var windowed = [Float](repeating: 0, count: n)
        vDSP_vmul(frame, 1, window, 1, &windowed, 1, vDSP_Length(n))
        windowed.withUnsafeBufferPointer { wp in
            wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { cp in
                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(n / 2))
                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(n / 2))
                    }
                }
            }
        }

        let binHz = sampleRate / Double(n)
        func bin(_ hz: Double) -> Int { min(n / 2 - 1, max(1, Int(hz / binHz))) }
        let lo = bin(Self.buzzerMinFrequency), hi = bin(min(Self.buzzerMaxFrequency, sampleRate / 2 - binHz))
        let totalLo = bin(300), totalHi = bin(min(8000, sampleRate / 2 - binHz))

        var peakBin = lo
        for k in lo...hi where mags[k] > mags[peakBin] { peakBin = k }
        let band = mags[max(0, peakBin - 2)...min(n / 2 - 1, peakBin + 2)].reduce(0, +)
        let total = mags[totalLo...totalHi].reduce(0, +)
        let tonal = rms > Self.buzzerMinRMS && total > 0 && band / total > Self.buzzerTonality
        let frequency = Double(peakBin) * binHz
        let time = Double(startSample) / sampleRate

        if tonal {
            if tonalRun > 0, abs(frequency - tonalRunFrequency) <= tonalRunFrequency * 0.04 {
                tonalRun += 1
            } else {
                tonalRun = 1
                tonalRunStart = time
                tonalRunFrequency = frequency
            }
            toneActive = tonalRun >= 2
            let windowDuration = Double(n) / sampleRate
            if listenForBuzzer, Double(tonalRun) * windowDuration >= Self.buzzerMinDuration {
                listenForBuzzer = false
                onEvent?(Event(kind: .buzzer, time: tonalRunStart))
            }
        } else {
            if toneActive { toneEndTime = time }
            toneActive = false
            tonalRun = 0
        }
    }
}
