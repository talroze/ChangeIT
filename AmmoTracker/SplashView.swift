import SwiftUI

/// Launch splash: logo, app name and version, shown for `duration` seconds when the app starts.
/// The version is read from the bundle (MARKETING_VERSION), so bumping it there updates the splash.
struct SplashView: View {

    static let duration: TimeInterval = 2.0

    static var versionText: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return "v" + v
    }

    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 8) {
                Image(systemName: "scope")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.black)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(Color.orange))
                    .scaleEffect(appeared ? 1 : 0.7)
                Text("Ammo Tracker")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(Self.versionText)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                Text("made by: Tal Rosenstein")
                    .font(.system(size: 10, weight: .regular, design: .rounded))
                    .foregroundColor(.gray.opacity(0.8))
            }
            .opacity(appeared ? 1 : 0)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.35)) { appeared = true } }
    }
}
