import SwiftUI
import Charts

/// Shot timer page (swipe right from the round counter).
struct ShotTimerView: View {
    @ObservedObject var timer: ShotTimer

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                switch timer.state {
                case .idle:
                    idle.transition(.opacity)
                case .waitingForBuzzer:
                    ListeningView(onCancel: timer.stop).transition(.opacity)
                case .running:
                    running.transition(.opacity)
                case .finished:
                    finished.transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: timer.state)
        }
    }

    // MARK: - Idle

    private var idle: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Shot Timer")
                    .font(.headline)
                    .foregroundColor(.white)

                Button {
                    #if targetEnvironment(simulator)
                    timer.simulateRun()
                    #else
                    timer.arm()
                    #endif
                } label: {
                    Label("Arm", systemImage: "ear.and.waveform")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.green))
                }
                .buttonStyle(PlainButtonStyle())
                .handGestureShortcut(.primaryAction)

                Text("Waits for the buzzer, then times every shot")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)

                Button("Start now (no buzzer)") { timer.startNow() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.orange)
                    .buttonStyle(PlainButtonStyle())

                if let error = timer.errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                }

                if let last = timer.lastSession {
                    NavigationLink(destination: SessionDetailView(session: last)) {
                        SessionSummaryRow(session: last, title: "Last run")
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.top, 4)

                    NavigationLink(destination: HistoryView(timer: timer)) {
                        Text("History (\(timer.sessions.count))")
                            .font(.system(size: 13))
                            .foregroundColor(.blue)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Running

    private var running: some View {
        VStack(spacing: 2) {
            Text(formatClock(timer.elapsed))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
            HStack(spacing: 14) {
                stat("SHOTS", "\(timer.shots.count)", .green)
                stat("SPLIT", timer.shots.count >= 2
                     ? String(format: "%.2f", timer.shots[timer.shots.count - 1] - timer.shots[timer.shots.count - 2])
                     : "–", .yellow)
                stat("FIRST", timer.shots.first.map { String(format: "%.2f", $0) } ?? "–", .orange)
            }
            SplitChart(shotTimes: timer.shots)
                .frame(height: 44)
                .padding(.horizontal, 6)
                .animation(.easeOut(duration: 0.2), value: timer.shots.count)
            Text("Auto-stop in \(Int(timer.quietRemaining.rounded(.up)))s")
                .font(.system(size: 10))
                .foregroundColor(.gray)
            Button(action: timer.stop) {
                Text("STOP")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.red))
            }
            .buttonStyle(PlainButtonStyle())
            .handGestureShortcut(.primaryAction)
            .padding(.horizontal, 10)
        }
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.gray)
        }
    }

    // MARK: - Finished

    private var finished: some View {
        Group {
            if let last = timer.lastSession, !timer.shots.isEmpty {
                SessionDetailView(session: last, onDone: timer.dismissResult)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "speaker.slash")
                        .font(.system(size: 34))
                        .foregroundColor(.gray)
                    Text("No shots heard")
                        .font(.headline)
                        .foregroundColor(.white)
                    Button("OK", action: timer.dismissResult)
                        .buttonStyle(PlainButtonStyle())
                        .foregroundColor(.green)
                }
            }
        }
    }
}

// MARK: - Listening animation

private struct ListeningView: View {
    let onCancel: () -> Void
    @State private var wave = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                ForEach(0..<3) { i in
                    Circle()
                        .stroke(Color.green.opacity(0.6), lineWidth: 2)
                        .scaleEffect(wave ? 1.6 : 0.6)
                        .opacity(wave ? 0 : 0.9)
                        .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)
                            .delay(Double(i) * 0.5), value: wave)
                }
                Image(systemName: "ear.and.waveform")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.green)
            }
            .frame(width: 90, height: 90)
            Text("Listening for buzzer…")
                .font(.headline)
                .foregroundColor(.white)
            Button("Cancel", action: onCancel)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.gray)
                .buttonStyle(PlainButtonStyle())
                .handGestureShortcut(.primaryAction)
        }
        .onAppear { wave = true }
    }
}

// MARK: - Detail / history

/// Stats, split chart and per-shot list for one run.
struct SessionDetailView: View {
    let session: TimerSession
    var onDone: (() -> Void)? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    tile("Shots", "\(session.shotCount)", .green)
                    tile("Total", fmt(session.total), .white)
                    tile(session.startedByBuzzer ? "First (draw)" : "First", fmt(session.firstShot), .orange)
                    tile("Best split", fmt(session.bestSplit), .yellow)
                }
                if let avg = session.averageSplit {
                    Text("Avg split \(String(format: "%.2f", avg)) s")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                }
                SplitChart(shotTimes: session.shotTimes, showAverage: true)
                    .frame(height: 70)
                VStack(spacing: 3) {
                    ForEach(Array(session.shotTimes.enumerated()), id: \.offset) { i, t in
                        HStack {
                            Text("#\(i + 1)")
                                .foregroundColor(.gray)
                                .frame(width: 30, alignment: .leading)
                            Text(i == 0 ? String(format: "%.2f", t) : String(format: "+%.2f", t - session.shotTimes[i - 1]))
                                .foregroundColor(i == 0 ? .orange : .white)
                            Spacer()
                            Text(String(format: "%.2f", t))
                                .foregroundColor(.gray)
                        }
                        .font(.system(size: 13, design: .rounded))
                        .monospacedDigit()
                    }
                }
                if let onDone {
                    Button("Done", action: onDone)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.green))
                        .buttonStyle(PlainButtonStyle())
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle(session.date.formatted(date: .omitted, time: .shortened))
    }

    private func tile(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
    }

    private func fmt(_ v: Double?) -> String { v.map { String(format: "%.2f", $0) } ?? "–" }
}

private struct HistoryView: View {
    @ObservedObject var timer: ShotTimer

    var body: some View {
        List {
            ForEach(timer.sessions) { s in
                NavigationLink(destination: SessionDetailView(session: s)) {
                    SessionSummaryRow(session: s, title: s.date.formatted(date: .abbreviated, time: .shortened))
                }
            }
            .onDelete { idx in idx.map { timer.sessions[$0] }.forEach(timer.delete) }
        }
        .navigationTitle("History")
    }
}

private struct SessionSummaryRow: View {
    let session: TimerSession
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(.gray)
            HStack {
                Text("\(session.shotCount) shots")
                    .foregroundColor(.green)
                Spacer()
                Text(session.total.map { String(format: "%.2f s", $0) } ?? "–")
                    .foregroundColor(.white)
                    .monospacedDigit()
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
    }
}

// MARK: - Chart

/// Bar per shot: the first bar is the draw (buzzer → first shot), the rest are splits.
struct SplitChart: View {
    let shotTimes: [Double]
    var showAverage = false

    private struct Bar: Identifiable {
        let id: Int
        let value: Double
        let isDraw: Bool
    }

    private var bars: [Bar] {
        shotTimes.enumerated().map { i, t in
            Bar(id: i + 1, value: i == 0 ? t : t - shotTimes[i - 1], isDraw: i == 0)
        }
    }

    var body: some View {
        let splits = bars.filter { !$0.isDraw }.map(\.value)
        let best = splits.min()
        Chart {
            ForEach(bars) { b in
                BarMark(x: .value("Shot", "\(b.id)"), y: .value("Seconds", b.value))
                    .foregroundStyle(b.isDraw ? Color.orange : (b.value == best ? Color.yellow : Color.green))
                    .cornerRadius(2)
            }
            if showAverage, !splits.isEmpty {
                RuleMark(y: .value("Avg", splits.reduce(0, +) / Double(splits.count)))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel().font(.system(size: 8))
            }
        }
    }
}

/// m:ss.cc
func formatClock(_ t: Double) -> String {
    let t = max(0, t)
    let m = Int(t) / 60
    let s = t - Double(m * 60)
    return String(format: "%d:%05.2f", m, s)
}
