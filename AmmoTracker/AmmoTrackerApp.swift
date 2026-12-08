import SwiftUI

@main
struct AmmoTrackerApp: App {

    @StateObject private var viewModel = AppViewModel()
    @StateObject private var shotTimer = ShotTimer()
    @Environment(\.scenePhase) private var scenePhase
    /// 0 = round counter, 1 = shot timer (swipe left/right between them).
    @State private var page = 0
    /// Launch splash with the version number, hidden after `SplashView.duration`.
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                TabView(selection: $page) {
                    counterPage.tag(0)
                    ShotTimerView(timer: shotTimer).tag(1)
                }
                .tabViewStyle(.page)
                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .task {
                try? await Task.sleep(nanoseconds: UInt64(SplashView.duration * 1_000_000_000))
                withAnimation(.easeInOut(duration: 0.3)) { showSplash = false }
            }
            .onAppear {
                #if DEBUG
                // Screenshot/testing aid: `-demoTimer` opens the shot timer page,
                // `-demoTimerRun` also plays a simulated stage (simulator only).
                if CommandLine.arguments.contains("-demoTimer") { page = 1 }
                #if targetEnvironment(simulator)
                if CommandLine.arguments.contains("-demoTimerRun") {
                    page = 1
                    shotTimer.simulateRun()
                }
                #endif
                #endif
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    // Re-check motion permission after user may have changed it in Settings
                    viewModel.motionManager.refreshAuthorizationStatus()
                }
            }
            .alert(
                "Motion Access Required",
                isPresented: Binding(
                    get: { viewModel.motionPermissionDenied },
                    set: { _ in }   // read-only; user must go to Settings
                )
            ) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Motion access is required to detect shots and reloads. Please enable it in Settings.")
            }
        }
    }

    private var counterPage: some View {
        NavigationStack {
            #if DEBUG
            // Screenshot/testing aid: `-demoCalibrate menu|shot|reload` opens calibration
            // (and starts the given recording).
            if let i = CommandLine.arguments.firstIndex(of: "-demoCalibrate"),
               i + 1 < CommandLine.arguments.count {
                CalibrationView(motionManager: viewModel.motionManager,
                                gestureModelStore: viewModel.gestureModelStore,
                                autoStart: CalibrationManager.Kind(rawValue: CommandLine.arguments[i + 1]))
            } else {
                CounterView(viewModel: viewModel)
            }
            #else
            CounterView(viewModel: viewModel)
            #endif
        }
    }
}
