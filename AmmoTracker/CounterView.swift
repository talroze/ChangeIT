import SwiftUI

/// Primary view for AmmoTracker Watch.
/// Renders either setup mode (magazine size dial) or tracking mode (round counter)
/// depending on `viewModel.appMode`.
struct CounterView: View {

    @ObservedObject var viewModel: AppViewModel

    // Zoom animation scale state
    @State private var counterScale: CGFloat = 1.0

    // Digital Crown binding — maps to a Double for smooth rotation
    @State private var crownValue: Double

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        _crownValue = State(initialValue: Double(viewModel.magazineSize))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()

                if viewModel.appMode == .setup {
                    setupView(geometry: geometry)
                } else {
                    trackingView(geometry: geometry)
                }
            }
        }
        .onChange(of: viewModel.zoomAnimationToken) {
            playZoomAnimation()
        }
    }

    // MARK: - Setup Mode

    private func setupView(geometry: GeometryProxy) -> some View {
        let w = geometry.size.width
        let ring = w * 0.55
        let button = w * 0.19

        return VStack(spacing: 6) {
            HStack {
                // Calibration button (top-left, out of the way of the main controls)
                NavigationLink(destination: CalibrationView(
                    motionManager: viewModel.motionManager,
                    gestureModelStore: viewModel.gestureModelStore,
                    onChanged: { viewModel.reloadCalibrations() }
                )) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.orange)
                }
                .buttonStyle(PlainButtonStyle())
                Spacer()
            }
            .padding(.horizontal, 6)

            Spacer(minLength: 0)

            // [−]  (ring + number)  [+]
            HStack(spacing: 4) {
                stepButton(systemName: "minus", color: .red, size: button,
                           enabled: viewModel.isMinusEnabled) {
                    viewModel.decrementMagazineSize()
                    crownValue = Double(viewModel.magazineSize)
                }

                ZStack {
                    RoundRing(total: viewModel.magazineSize,
                              remaining: viewModel.magazineSize,
                              color: .green)
                    Text("\(viewModel.magazineSize)")
                        .font(.system(size: ring * 0.42, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .scaleEffect(counterScale)
                        .minimumScaleFactor(0.5)
                        .monospacedDigit()
                }
                .frame(width: ring, height: ring)
                .contentShape(Circle())
                .focusable(true)
                .digitalCrownRotation(
                    $crownValue,
                    from: 1.0, through: 99.0, by: 1.0,
                    sensitivity: .medium,
                    isContinuous: false,
                    isHapticFeedbackEnabled: true
                )
                .onChange(of: crownValue) { _, newVal in
                    viewModel.setMagazineSize(Int(newVal.rounded()))
                }
                // Tapping the number starts the session (crown *press* is reserved by watchOS)
                .onTapGesture { viewModel.tapSet() }

                stepButton(systemName: "plus", color: .green, size: button,
                           enabled: viewModel.isPlusEnabled) {
                    viewModel.incrementMagazineSize()
                    crownValue = Double(viewModel.magazineSize)
                }
            }

            Spacer(minLength: 0)

            // SET button — also triggered by the double-tap hand gesture
            Button {
                viewModel.tapSet()
            } label: {
                Text("SET")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(viewModel.motionPermissionDenied ? Color.gray : Color.green)
                    .cornerRadius(16)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(viewModel.motionPermissionDenied)
            .handGestureShortcut(.primaryAction)
            .padding(.horizontal, 8)

            if viewModel.motionPermissionDenied {
                Text("Motion access denied")
                    .font(.caption2)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 4)
    }

    private func stepButton(systemName: String, color: Color, size: CGFloat,
                            enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.45, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(enabled ? color : Color.gray.opacity(0.35)))
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }

    // MARK: - Tracking Mode

    private func trackingView(geometry: GeometryProxy) -> some View {
        let w = geometry.size.width
        let ring = w * 0.6

        return VStack(spacing: 6) {
            #if targetEnvironment(simulator)
            // Simulator has no motion sensors — fake the two gestures.
            HStack(spacing: 8) {
                debugButton("Shot") { viewModel.recordShot() }
                debugButton("Reload") { viewModel.recordReload() }
            }
            #endif

            Spacer(minLength: 0)

            ZStack {
                RoundRing(total: viewModel.magazineSize,
                          remaining: viewModel.roundCounter,
                          color: viewModel.counterColor)
                VStack(spacing: 0) {
                    Text("\(viewModel.roundCounter)")
                        .font(.system(size: ring * 0.42, weight: .bold, design: .rounded))
                        .foregroundColor(viewModel.counterColor)
                        .scaleEffect(counterScale)
                        .minimumScaleFactor(0.3)
                        .monospacedDigit()
                    if viewModel.roundCounter == 0 {
                        Text("EMPTY")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.red)
                    } else if viewModel.roundCounter == 1 {
                        Text("LAST")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.red)
                    }
                }
            }
            .frame(width: ring, height: ring)

            Spacer(minLength: 0)

            // RELOAD + STOP row
            HStack(spacing: 16) {
                Button {
                    viewModel.tapManualReload()
                } label: {
                    Text("RELOAD")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.blue)
                        .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())

                Button {
                    viewModel.tapStop()
                } label: {
                    Text("STOP")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.red)
                        .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 8)
        }
        .padding(.vertical, 4)
    }

    #if targetEnvironment(simulator)
    private func debugButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.yellow)
                .cornerRadius(8)
        }
        .buttonStyle(PlainButtonStyle())
    }
    #endif

    // MARK: - Zoom Animation

    private func playZoomAnimation() {
        counterScale = 1.0
        withAnimation(.easeOut(duration: 0.15)) {
            counterScale = 1.5
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeIn(duration: 0.15)) {
                counterScale = 1.0
            }
        }
    }
}

/// Dial around the counter. Up to `maxSegments` rounds it shows one segment per round
/// (like looking at a magazine); larger magazines use a continuous arc.
struct RoundRing: View {
    let total: Int
    let remaining: Int
    let color: Color

    static let maxSegments = 40

    var body: some View {
        GeometryReader { geo in
            let lineWidth = max(4, geo.size.width * 0.075)
            ZStack {
                if total <= Self.maxSegments && total > 0 {
                    let gap = total > 1 ? min(0.012, 0.25 / Double(total)) : 0
                    ForEach(0..<total, id: \.self) { i in
                        let start = Double(i) / Double(total) + gap / 2
                        let end = Double(i + 1) / Double(total) - gap / 2
                        Circle()
                            .trim(from: start, to: max(start, end))
                            .stroke(i < remaining ? color : Color.gray.opacity(0.25),
                                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    }
                } else {
                    Circle()
                        .stroke(Color.gray.opacity(0.25), lineWidth: lineWidth)
                    Circle()
                        .trim(from: 0, to: total > 0 ? Double(remaining) / Double(total) : 0)
                        .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                }
            }
            .rotationEffect(.degrees(-90))
            .padding(lineWidth / 2)
            .animation(.easeInOut(duration: 0.2), value: remaining)
            .animation(.easeInOut(duration: 0.2), value: total)
        }
    }
}

#Preview {
    NavigationStack {
        CounterView(viewModel: AppViewModel())
    }
}
