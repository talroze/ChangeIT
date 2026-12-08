import SwiftUI
import WatchKit

struct ContentView: View {
    @StateObject private var motionManager = MotionManager()
    @State private var magazineSize: Int = 19
    @State private var magazineSizeDouble: Double = 19.0
    @State private var currentAmmo: Int = 19
    @State private var isTracking: Bool = false
    @State private var showingSetup: Bool = true
    
    var body: some View {
        NavigationView {
            if showingSetup {
                setupView
            } else {
                trackingView
            }
        }
    }
    
    // MARK: - Setup View
    private var setupView: some View {
        VStack(spacing: 5) {
            Text("Magazine Size")
                .font(.caption)
                .foregroundColor(.white)
            
            // Circular picker with Digital Crown support
            ZStack {
                // Background circle
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 2)
                    .frame(width: 80, height: 80)
                
                // Progress circle
                Circle()
                    .trim(from: 0, to: CGFloat(magazineSize) / 99.0)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 80, height: 80)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: magazineSize)
                
                // Center display
                Text("\(magazineSize)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.green)
            }
            .focusable(true)
            .digitalCrownRotation($magazineSizeDouble, from: 1.0, through: 99.0, by: 1.0, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: magazineSizeDouble) { newValue in
                magazineSize = Int(newValue.rounded())
                currentAmmo = magazineSize
            }
            .onTapGesture {
                WKInterfaceDevice.current().play(.click)
            }
            
            // Plus/Minus buttons
            HStack(spacing: 30) {
                Button(action: {
                    if magazineSize > 1 {
                        magazineSize -= 1
                        magazineSizeDouble = Double(magazineSize)
                        currentAmmo = magazineSize
                        WKInterfaceDevice.current().play(.click)
                    }
                }) {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundColor(magazineSize > 1 ? .red : .gray)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(magazineSize <= 1)
                
                Button(action: {
                    if magazineSize < 99 {
                        magazineSize += 1
                        magazineSizeDouble = Double(magazineSize)
                        currentAmmo = magazineSize
                        WKInterfaceDevice.current().play(.click)
                    }
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundColor(magazineSize < 99 ? .green : .gray)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(magazineSize >= 99)
            }
            
            Text("Crown • Tap • +/-")
                .font(.caption2)
                .foregroundColor(.gray)
            
            Spacer()
            
            Button(action: {
                showingSetup = false
                $motionManager.startTracking { [self] in
                    if currentAmmo > 0 {
                        currentAmmo -= 1
                        
                        // Vibrate when 1 bullet left
                        if currentAmmo == 1 {
                            WKInterfaceDevice.current().play(.notification)
                        } else {
                            WKInterfaceDevice.current().play(.click)
                        }
                    }
                }
            }) {
                Text("START")
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.green)
                    .cornerRadius(18)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.black)
    }
    
    // MARK: - Tracking View
    private var trackingView: some View {
        VStack(spacing: 15) {
            // Ammo count display
            Text("\(currentAmmo)")
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundColor(currentAmmo <= 1 ? .red : .white)
                .animation(.easeInOut(duration: 0.3), value: currentAmmo)
            
            Text(currentAmmo == 1 ? "LAST ROUND!" : "ROUNDS LEFT")
                .font(.caption)
                .foregroundColor(currentAmmo <= 1 ? .red : .gray)
                .fontWeight(.semibold)
            
            Spacer()
            
            HStack(spacing: 20) {
                // Reset button
                Button(action: {
                    currentAmmo = magazineSize
                    WKInterfaceDevice.current().play(.click)
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.title3)
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
                
                // Stop button
                Button(action: {
                    $motionManager.stopTracking
                    showingSetup = true
                    currentAmmo = magazineSize
                }) {
                    Text("STOP")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(Color.red)
                        .cornerRadius(15)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding()
        .background(Color.black)
        .onAppear {
            isTracking = true
        }
        .onDisappear {
            isTracking = false
            $motionManager.stopTracking
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
