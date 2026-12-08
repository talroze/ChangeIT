import SwiftUI
import Charts
import WatchConnectivity

/// iPhone app: carries the AmmoTracker watch app and shows shot-timer history sent from the watch.
@main
struct AmmoTrackerCompanionApp: App {
    @StateObject private var model = PhoneSessions()

    var body: some Scene {
        WindowGroup {
            SessionsListView(model: model)
        }
    }
}

// MARK: - Receiving

/// Receives finished runs from the watch (WatchConnectivity) and keeps them on the phone.
@MainActor
final class PhoneSessions: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var sessions: [TimerSession]
    private let store = TimerSessionStore()

    override init() {
        sessions = store.load()
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func delete(_ session: TimerSession) {
        sessions = store.delete(id: session.id)
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let data = userInfo["timerSession"] as? Data,
              let run = try? JSONDecoder().decode(TimerSession.self, from: data) else { return }
        Task { @MainActor in self.sessions = self.store.add(run) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}

// MARK: - List

struct SessionsListView: View {
    @ObservedObject var model: PhoneSessions
    @State private var path: [TimerSession] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if model.sessions.isEmpty {
                    ContentUnavailableView {
                        Label("No runs yet", systemImage: "applewatch.radiowaves.left.and.right")
                    } description: {
                        Text("Swipe to the Shot Timer on your Apple Watch and tap Arm. Each finished run appears here automatically.")
                    }
                } else {
                    List {
                        ForEach(model.sessions) { s in
                            NavigationLink(value: s) { SessionRow(session: s) }
                        }
                        .onDelete { idx in idx.map { model.sessions[$0] }.forEach(model.delete) }
                    }
                }
            }
            .navigationTitle("Shot Timer")
            .navigationDestination(for: TimerSession.self) { SessionDetail(session: $0) }
        }
        .onAppear {
            #if DEBUG
            // Screenshot/testing aid: `-demoOpenFirst` opens the newest run.
            if CommandLine.arguments.contains("-demoOpenFirst"), let first = model.sessions.first {
                path = [first]
            }
            #endif
        }
    }
}

extension TimerSession: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

private struct SessionRow: View {
    let session: TimerSession

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.headline)
                Text("\(session.shotCount) shots · first \(fmt(session.firstShot)) · best \(fmt(session.bestSplit))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(fmt(session.total))
                .font(.title3.bold().monospacedDigit())
        }
    }
}

// MARK: - Detail

struct SessionDetail: View {
    let session: TimerSession

    private struct Bar: Identifiable {
        let id: Int
        let value: Double
        let isDraw: Bool
    }

    private var bars: [Bar] {
        session.shotTimes.enumerated().map { i, t in
            Bar(id: i + 1, value: i == 0 ? t : t - session.shotTimes[i - 1], isDraw: i == 0)
        }
    }

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                    stat("Shots", "\(session.shotCount)", .green)
                    stat("Total", fmt(session.total), .primary)
                    stat(session.startedByBuzzer ? "First (draw)" : "First", fmt(session.firstShot), .orange)
                    stat("Best split", fmt(session.bestSplit), .yellow)
                    stat("Avg split", fmt(session.averageSplit), .blue)
                    stat("Worst split", fmt(session.splits.max()), .red)
                }
                .padding(.vertical, 4)
            }

            Section("Splits") {
                let best = session.bestSplit
                Chart {
                    ForEach(bars) { b in
                        BarMark(x: .value("Shot", b.id), y: .value("Seconds", b.value))
                            .foregroundStyle(b.isDraw ? Color.orange : (b.value == best ? Color.yellow : Color.green))
                            .annotation(position: .top) {
                                Text(String(format: "%.2f", b.value))
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                    }
                    if let avg = session.averageSplit {
                        RuleMark(y: .value("Average split", avg))
                            .foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .annotation(position: .trailing, alignment: .leading) {
                                Text("avg").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartXAxisLabel("Shot")
                .chartYAxisLabel("Seconds")
                .frame(height: 220)
                .padding(.vertical, 6)

                Chart {
                    ForEach(Array(session.shotTimes.enumerated()), id: \.offset) { i, t in
                        PointMark(x: .value("Time", t), y: .value("Lane", "Shots"))
                            .foregroundStyle(i == 0 ? Color.orange : Color.green)
                            .symbolSize(60)
                    }
                }
                .chartXAxisLabel("Seconds after \(session.startedByBuzzer ? "buzzer" : "start")")
                .chartYAxis(.hidden)
                .frame(height: 70)
            }

            Section("Shots") {
                ForEach(Array(session.shotTimes.enumerated()), id: \.offset) { i, t in
                    HStack {
                        Text("#\(i + 1)").foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                        Text(i == 0 ? fmt(t) + (session.startedByBuzzer ? "  draw" : "")
                                    : "+" + fmt(t - session.shotTimes[i - 1]))
                            .foregroundStyle(i == 0 ? Color.orange : Color.primary)
                        Spacer()
                        Text(fmt(t)).foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }
            }
        }
        .navigationTitle(session.date.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold().monospacedDigit()).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private func fmt(_ v: Double?) -> String { v.map { String(format: "%.2f", $0) } ?? "–" }
