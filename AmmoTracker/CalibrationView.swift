import SwiftUI

/// Calibration screen: pick Shot or Magazine change, then a 3-second animated countdown,
/// a 2.5-second recording (one vibration to start, two to stop) and an animated result.
struct CalibrationView: View {

    let motionManager: MotionManager
    let gestureModelStore: GestureModelStore
    /// Called after a calibration is saved or reset so detectors pick it up immediately.
    var onChanged: () -> Void = {}
    /// Debug/screenshot aid: start this calibration as soon as the view appears.
    var autoStart: CalibrationManager.Kind? = nil

    @StateObject private var manager = CalibrationManager()
    @State private var shot: ShotCalibration?
    @State private var reload: GestureModel?
    @State private var flickReload = AppViewModel.flickReloadEnabled

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch manager.phase {
            case .idle:
                menu
                    .transition(.opacity)
            case .countdown(let n):
                CountdownView(number: n, kind: manager.kind)
                    .transition(.opacity)
            case .recording:
                RecordingView(progress: manager.recordingProgress,
                              level: manager.liveLevel, kind: manager.kind)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            case .success(let message):
                ResultView(ok: true, message: message,
                           primary: ("Done", { manager.cancel() }), secondary: nil)
                    .transition(.opacity)
            case .failure(let message):
                ResultView(ok: false, message: message,
                           primary: ("Try again", { start(manager.kind) }),
                           secondary: ("Back", { manager.cancel() }))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: manager.phase)
        .navigationTitle("Calibrate")
        .onAppear {
            refresh()
            manager.onSaved = {
                refresh()
                onChanged()
            }
            if let autoStart { start(autoStart) }
        }
        .onDisappear { manager.cancel() }
    }

    // MARK: - Menu

    private var menu: some View {
        ScrollView {
            VStack(spacing: 8) {
                CalibrationRow(icon: "scope", color: .orange, title: "Shot",
                               status: shot.map { String(format: "Trigger %.1f g", $0.threshold) }
                                   ?? String(format: "Default %.1f g", ShotDetector.accelerationThreshold)) {
                    start(.shot)
                }
                CalibrationRow(icon: "arrow.triangle.2.circlepath", color: .blue, title: "Magazine change",
                               status: reload != nil ? "Calibrated" : "Default (90° tilt)") {
                    start(.reload)
                }
                Toggle(isOn: $flickReload) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Wrist flick = reload")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Quick twist away and back")
                            .font(.system(size: 11))
                            .foregroundColor(.gray)
                    }
                }
                .tint(.blue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.1)))
                .onChange(of: flickReload) {
                    AppViewModel.flickReloadEnabled = flickReload
                    onChanged()
                }
                if shot != nil || reload != nil {
                    Button("Reset to defaults") {
                        gestureModelStore.clear()
                        gestureModelStore.clearShot()
                        refresh()
                        onChanged()
                    }
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .buttonStyle(PlainButtonStyle())
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func start(_ kind: CalibrationManager.Kind) {
        manager.start(kind, motionManager: motionManager, store: gestureModelStore)
    }

    private func refresh() {
        shot = gestureModelStore.loadShot()
        reload = gestureModelStore.load()
    }
}

// MARK: - Menu row

private struct CalibrationRow: View {
    let icon: String
    let color: Color
    let title: String
    let status: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.black)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(color))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                }
                Spacer(minLength: 0)
                Image(systemName: "record.circle")
                    .foregroundColor(color)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Countdown

private struct CountdownView: View {
    let number: Int
    let kind: CalibrationManager.Kind

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.25), lineWidth: 8)
                // Ring empties over each second; re-created per number so the sweep restarts.
                SweepRing()
                    .id(number)
                Text("\(number)")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .id(number)
                    .transition(.asymmetric(insertion: .scale(scale: 1.8).combined(with: .opacity),
                                            removal: .scale(scale: 0.4).combined(with: .opacity)))
            }
            .frame(width: 110, height: 110)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: number)

            Text("Get ready")
                .font(.headline)
                .foregroundColor(.orange)
            Text(kind.instruction)
                .font(.caption2)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }
}

/// Orange ring that drains from full to empty over one second, starting when it appears.
/// Driven by the clock (TimelineView) rather than an implicit animation, so the screen's
/// fade transition can't override its timing.
private struct SweepRing: View {
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { context in
            let remaining = max(0, 1 - context.date.timeIntervalSince(start))
            Circle()
                .trim(from: 0, to: remaining)
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Recording

private struct RecordingView: View {
    let progress: Double
    let level: Double
    let kind: CalibrationManager.Kind

    @State private var pulse = false

    /// Full-scale value for the live meter: 6 g for recoil, ~90° for tilt.
    private var levelFraction: Double {
        min(1, level / (kind == .shot ? 6.0 : .pi / 2))
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.25), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.red, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 12, height: 12)
                            .scaleEffect(pulse ? 1.25 : 0.75)
                            .opacity(pulse ? 1 : 0.5)
                        Text("REC")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundColor(.red)
                    }
                    // Live motion meter
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.gray.opacity(0.3))
                        Capsule()
                            .fill(levelFraction > 0.4 ? Color.green : Color.yellow)
                            .frame(width: 70 * levelFraction)
                            .animation(.easeOut(duration: 0.08), value: levelFraction)
                    }
                    .frame(width: 70, height: 7)
                    Text(String(format: "%.1fs", max(0, CalibrationManager.recordDuration * (1 - progress))))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.gray)
                        .monospacedDigit()
                }
            }
            .frame(width: 120, height: 120)

            Text(kind == .shot ? "Fire now" : "Change magazine now")
                .font(.headline)
                .foregroundColor(.white)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

// MARK: - Result

private struct ResultView: View {
    let ok: Bool
    let message: String
    let primary: (String, () -> Void)
    let secondary: (String, () -> Void)?

    @State private var appeared = false
    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 54, weight: .bold))
                .foregroundColor(ok ? .green : .red)
                .scaleEffect(appeared ? 1 : 0.3)
                .rotationEffect(.degrees(appeared ? 0 : -90))
                .offset(x: shake)
            Text(ok ? "Saved" : "Not saved")
                .font(.headline)
                .foregroundColor(.white)
            Text(message)
                .font(.caption2)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(appeared ? 1 : 0)
            HStack(spacing: 8) {
                if let secondary {
                    pill(secondary.0, color: .gray, action: secondary.1)
                }
                pill(primary.0, color: ok ? .green : .orange, action: primary.1)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 6)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { appeared = true }
            if !ok {
                // short "no" shake
                withAnimation(.easeInOut(duration: 0.07).repeatCount(5, autoreverses: true).delay(0.35)) {
                    shake = 6
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { shake = 0 }
            }
        }
    }

    private func pill(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(color))
        }
        .buttonStyle(PlainButtonStyle())
    }
}
