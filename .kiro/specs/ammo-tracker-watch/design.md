# Design Document: AmmoTracker Watch

## Overview

AmmoTracker Watch is a watchOS app for Apple Watch Series 4+ (rectangular screen) that replaces manual round counting during live-fire shooting sessions. The app detects recoil-driven wrist movements via CoreMotion, maintains a round counter that counts down from a configured magazine size, alerts the shooter at low ammo, and resets automatically when a reload gesture is detected.

The existing codebase provides a working prototype with `AmmoTrackerApp.swift`, `ContentView.swift`, and `MotionManager.swift`. This design formalises the architecture, fills in missing features (calibration, reload detection, zoom animation, low-ammo audio, proper haptics), and defines the data structures and algorithms needed to implement the full requirements specification.

### Key Design Goals

- Sub-50 ms latency from shot/reload event to UI + haptic feedback
- Persistent `Gesture_Model` across app restarts (UserDefaults serialization)
- Clean separation between motion sensing, detection logic, and presentation
- Minimal battery draw: motion updates start only in tracking mode, stop immediately on STOP

---

## Architecture

The app follows a layered, observable architecture suited to watchOS SwiftUI:

```
┌─────────────────────────────────────────────────────────┐
│                    SwiftUI Layer                         │
│   CounterView (setup + tracking)  │  CalibrationView    │
└─────────────────┬───────────────────────────────────────┘
                  │  @ObservedObject / @StateObject
┌─────────────────▼───────────────────────────────────────┐
│                  AppViewModel                            │
│  (session state, counter, mode, animation trigger)       │
└──────┬───────────────────────────┬──────────────────────┘
       │                           │
┌──────▼──────────┐      ┌─────────▼────────────────────┐
│  ShotDetector   │      │     ReloadDetector           │
│ (threshold +    │      │  (GestureModel matching OR   │
│  refractory)   │      │   default 90° tilt fallback) │
└──────┬──────────┘      └─────────┬────────────────────┘
       │                           │
       └──────────┬────────────────┘
                  │
┌─────────────────▼───────────────────────────────────────┐
│               MotionManager                              │
│  (CMMotionManager, 50 Hz device motion stream)          │
└─────────────────────────────────────────────────────────┘
       │
┌──────▼──────────────────────────────────────────────────┐
│  GestureModelStore (UserDefaults persistence)           │
└─────────────────────────────────────────────────────────┘
       │
┌──────▼──────────────────────────────────────────────────┐
│  AlertCoordinator (haptics + audio, WKHapticType,       │
│                    WKAudioFilePlayer)                    │
└─────────────────────────────────────────────────────────┘
```

### Data Flow (tracking mode)

```
CMDeviceMotion (50 Hz)
        │
        ├──▶ ShotDetector.process(_:)
        │          │  shot classified?
        │          └──▶ AppViewModel.recordShot()
        │                   │
        │                   ├──▶ Round_Counter -= 1
        │                   ├──▶ trigger Zoom_Animation
        │                   └──▶ AlertCoordinator.shotAlert(counter:)
        │
        └──▶ ReloadDetector.process(_:)
                   │  reload classified?
                   └──▶ AppViewModel.recordReload()
                               │
                               ├──▶ Round_Counter = Magazine_Size
                               ├──▶ trigger Zoom_Animation
                               └──▶ AlertCoordinator.reloadAlert()
```

---

## Components and Interfaces

### 2.1 `AppViewModel`

Central `ObservableObject` that drives both views. Replaces the scattered `@State` variables in the current `ContentView`.

```swift
final class AppViewModel: ObservableObject {
    // --- Published state ---
    @Published var magazineSize: Int          // 1…99, persisted between sessions
    @Published var roundCounter: Int          // current rounds remaining
    @Published var appMode: AppMode           // .setup | .tracking
    @Published var zoomTrigger: Bool          // toggled to fire Zoom_Animation
    @Published var motionPermissionDenied: Bool

    // --- Sub-components (injected / owned) ---
    let motionManager: MotionManager
    let shotDetector: ShotDetector
    let reloadDetector: ReloadDetector
    let alertCoordinator: AlertCoordinator
    let gestureModelStore: GestureModelStore

    // --- Actions ---
    func incrementMagazineSize()
    func decrementMagazineSize()
    func setMagazineSize(_ value: Int)        // Crown binding target
    func tapSet()                             // setup → tracking
    func tapStop()                            // tracking → setup
    func tapManualReload()                    // RELOAD button
    func recordShot()                         // called by ShotDetector
    func recordReload()                       // called by ReloadDetector
}

enum AppMode { case setup, tracking }
```

### 2.2 `MotionManager`

Thin wrapper around `CMMotionManager`. Streams `CMDeviceMotion` at 50 Hz to registered processors. Handles permission request/denial lifecycle.

```swift
final class MotionManager: ObservableObject {
    @Published var authorizationStatus: CMAuthorizationStatus

    func requestAuthorization(completion: @escaping (Bool) -> Void)
    func startUpdates(handler: @escaping (CMDeviceMotion) -> Void)
    func stopUpdates()
    var isAvailable: Bool
}
```

The handler is called on a dedicated serial `OperationQueue` (not `.main`) to avoid blocking the UI thread. Detector objects dispatch back to main only to update `AppViewModel`.

### 2.3 `ShotDetector`

Stateless except for refractory timer. Processes each `CMDeviceMotion` sample.

```swift
final class ShotDetector {
    // Configuration
    static let accelerationThreshold: Double = 2.5   // g units
    static let refractoryInterval: TimeInterval = 0.5 // 500 ms

    private var lastShotTime: Date = .distantPast
    var onShotDetected: (() -> Void)?

    func process(_ motion: CMDeviceMotion)

    // Internal helpers
    private func magnitude(_ v: CMAcceleration) -> Double
    private func isRefractory(now: Date) -> Bool
}
```

Detection logic:

```
magnitude = √(x² + y² + z²)  where (x,y,z) = motion.userAcceleration
if magnitude > 2.5g AND (now - lastShotTime) > 0.5s:
    lastShotTime = now
    onShotDetected?()
```

The existing `MotionManager` also checks `rotationRate` — this design removes that secondary check and uses only `userAcceleration` magnitude per requirement 4.2. The rotation threshold caused false negatives on lighter-recoiling calibers.

### 2.4 `ReloadDetector`

Evaluates each motion sample against the stored `GestureModel`, or falls back to 90° tilt when no model is stored.

```swift
final class ReloadDetector {
    static let reloadRefractory: TimeInterval = 2.0  // 2 s between reloads
    static let defaultTiltDegrees: Double = 90.0

    private var lastReloadTime: Date = .distantPast
    var gestureModel: GestureModel?
    var onReloadDetected: (() -> Void)?

    func process(_ motion: CMDeviceMotion)

    // GestureModel-based matching
    private func matchesModel(_ motion: CMDeviceMotion) -> Bool

    // Default tilt fallback
    private func exceedsTiltThreshold(_ motion: CMDeviceMotion) -> Bool
}
```

**GestureModel matching algorithm:**
- Compare the current `CMAttitude` (pitch, roll, yaw) against the stored peak attitude from calibration
- Use Euclidean distance in attitude space with a tolerance radius stored in the model
- If distance < tolerance: match

**Default tilt fallback:**
- `abs(attitude.pitch) > π/2` OR `abs(attitude.roll) > π/2` → reload detected

### 2.5 `CalibrationManager`

Manages the short recording session on `CalibrationView`. Accumulates samples, validates length, extracts the peak attitude signature.

```swift
final class CalibrationManager: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var sampleCount: Int = 0
    @Published var errorMessage: String?

    func startRecording()
    func stopAndCommit(store: GestureModelStore) -> Bool
    // Returns false and sets errorMessage if < 10 samples collected
    func discard()

    private var buffer: [CMDeviceMotion] = []
    private func extractGestureModel(from buffer: [CMDeviceMotion]) -> GestureModel
}
```

`extractGestureModel` finds the sample with the largest combined attitude deviation from the first sample (the "peak" of the gesture), then stores that attitude plus a tolerance radius equal to 1.5× the median deviation across the buffer.

### 2.6 `GestureModelStore`

Handles persistence of the `GestureModel` to `UserDefaults`.

```swift
final class GestureModelStore {
    static let userDefaultsKey = "ammotracker.gestureModel"

    func save(_ model: GestureModel)
    func load() -> GestureModel?
    func clear()
}
```

### 2.7 `AlertCoordinator`

Centralises all haptic and audio feedback so timing invariants are enforced in one place.

```swift
final class AlertCoordinator {
    // Delivered together in same call to guarantee ≤50 ms separation (Req 5.4)
    func shotAlert(counter: Int)   // .click for >1, .notification+audio for ==1
    func reloadAlert()             // .success
    func manualReloadAlert()       // .success
}
```

Audio playback uses `WKAudioFilePlayer` with a bundled `.wav` file for the low-ammo warning. System sounds (`WKInterfaceDevice.current().play(.notification)`) are used for haptic-only events.

### 2.8 Views

#### `CounterView` (replaces `ContentView`)

Two internal states rendered inside the same view file, controlled by `appMode`.

| Mode | Content |
|------|---------|
| `.setup` | Large magazine-size number (60% width), ± buttons, calibration button, Digital Crown binding, SET button |
| `.tracking` | Large round counter (60% width, white or red), RELOAD button, STOP button, EMPTY label when 0 |

#### `CalibrationView`

Displayed via `NavigationLink` from `CounterView`. Instruction text + SET button. Reads from/writes to `CalibrationManager`.

---

## Data Models

### 3.1 `GestureModel`

```swift
struct GestureModel: Codable {
    /// Peak attitude captured during calibration
    let peakPitch: Double   // radians
    let peakRoll: Double    // radians
    let peakYaw: Double     // radians

    /// Matching tolerance radius (radians in attitude space)
    let toleranceRadius: Double

    /// Minimum number of samples used to build this model
    let sampleCount: Int

    /// When this model was recorded
    let recordedAt: Date
}
```

Serialisation: `JSONEncoder` → `UserDefaults` string. No external dependencies.

### 3.2 `AppMode`

```swift
enum AppMode: String, Codable {
    case setup
    case tracking
}
```

### 3.3 `ZoomAnimationState`

Drives the zoom animation via a `@Published` counter; every increment restarts the animation (satisfies requirement 2.2).

```swift
// Inside AppViewModel:
@Published private(set) var zoomAnimationToken: Int = 0

func triggerZoom() {
    zoomAnimationToken += 1
}
```

In the view:

```swift
Text("\(displayedNumber)")
    .scaleEffect(scale)
    .animation(
        .easeInOut(duration: 0.15)
        .repeatCount(2, autoreverses: true),
        value: zoomAnimationToken
    )
    .onChange(of: zoomAnimationToken) { _ in
        withAnimation(.easeInOut(duration: 0.15).repeatCount(2, autoreverses: true)) {
            scale = 1.5
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.easeInOut(duration: 0.15)) { scale = 1.0 }
        }
    }
```

Total duration: 300 ms (2 × 150 ms phases). Each new `zoomAnimationToken` value cancels the previous `.onChange` dispatch and begins fresh, satisfying requirement 2.2.

### 3.4 Motion Sample Buffer (Calibration)

```swift
// Inside CalibrationManager
private var buffer: [MotionSample] = []

struct MotionSample {
    let pitch: Double
    let roll: Double
    let yaw: Double
    let timestamp: TimeInterval   // CMDeviceMotion.timestamp
}
```

Minimum 10 samples (≥ 200 ms at 50 Hz) required before `stopAndCommit` proceeds.

---

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Magazine size always in [1, 99]

*For any* sequence of increment and/or decrement operations applied to `Magazine_Size` starting from any initial value in [1, 99], the resulting `Magazine_Size` SHALL always remain in the closed interval [1, 99].

**Validates: Requirements 1.3, 1.4, 1.5, 1.6, 1.7**

---

### Property 2: Button enable state matches size

*For any* `Magazine_Size` value in [1, 99], the plus (+) button SHALL be enabled if and only if `Magazine_Size` < 99, and the minus (−) button SHALL be enabled if and only if `Magazine_Size` > 1.

**Validates: Requirements 1.6, 1.7**

---

### Property 3: SET initialises round counter to magazine size

*For any* `Magazine_Size` in [1, 99], after `tapSet()` is invoked, the `Round_Counter` SHALL equal `Magazine_Size` and the `appMode` SHALL be `.tracking`.

**Validates: Requirements 1.11, 3.1, 3.2**

---

### Property 4: Zoom animation token increments on every number change

*For any* sequence of N changes to `Magazine_Size` (via increment, decrement, or Crown), the `zoomAnimationToken` SHALL equal its initial value plus N, ensuring every change restarts the animation from the beginning.

**Validates: Requirements 1.8, 2.1, 2.2**

---

### Property 5: Shot detection threshold and counter decrement

*For any* `CMDeviceMotion` sample where the `userAcceleration` magnitude (√(x²+y²+z²)) exceeds 2.5 g and the `ShotDetector` is not in its refractory period, the `ShotDetector` SHALL classify a shot, and if `Round_Counter` > 0, the `Round_Counter` SHALL decrement by exactly 1. If `Round_Counter` is 0, it SHALL remain 0.

**Validates: Requirements 4.2, 4.3, 4.6**

---

### Property 6: Shot refractory prevents double-count

*For any* two `CMDeviceMotion` samples that both exceed the acceleration threshold and are separated in time by less than 500 milliseconds, the `ShotDetector` SHALL classify at most one shot, regardless of the magnitudes of either sample.

**Validates: Requirements 4.5**

---

### Property 7: Any reload event resets counter to magazine size

*For any* `Round_Counter` value in [0, Magazine_Size] and any `Magazine_Size` in [1, 99], after either an automatic reload detection or a manual `tapManualReload()`, the `Round_Counter` SHALL equal `Magazine_Size`.

**Validates: Requirements 6.2, 9.2**

---

### Property 8: Reload refractory prevents double-reset

*For any* two reload gesture candidates separated in time by less than 2 seconds, the `ReloadDetector` SHALL trigger at most one reload, regardless of how well each candidate matches the stored `Gesture_Model`.

**Validates: Requirements 6.6**

---

### Property 9: Counter color invariant

*For any* `Round_Counter` value in [0, 99], the display color of the counter number SHALL be red (system red) if and only if the value is less than or equal to 1, and white (system white) for all values greater than 1.

**Validates: Requirements 5.3, 8.2, 8.3, 8.4**

---

### Property 10: Calibration buffer minimum length enforcement

*For any* calibration session where fewer than 10 motion samples have been recorded, calling `stopAndCommit` SHALL return `false`, display the error message "Motion too short — perform the reload motion again", and SHALL leave the stored `Gesture_Model` unchanged from its value before the calibration session began.

**Validates: Requirements 7.5**

---

### Property 11: Gesture model serialisation round-trip

*For any* `GestureModel` value (arbitrary pitch, roll, yaw in radian range, arbitrary tolerance and sample count), serialising it with `GestureModelStore.save(_:)` and then immediately loading it with `GestureModelStore.load()` SHALL produce a value equal to the original across all fields.

**Validates: Requirements 7.4, 7.7**

---

### Property 12: STOP preserves magazine size and returns to setup

*For any* `Magazine_Size` in [1, 99], after `tapStop()` is invoked during tracking mode, the `appMode` SHALL be `.setup` and the `magazineSize` SHALL equal its value at the time `tapStop()` was called.

**Validates: Requirements 9.4, 9.5, 9.6**

---

## Error Handling

| Error Condition | Detection | Response |
|---|---|---|
| CoreMotion unavailable | `CMMotionManager.isDeviceMotionAvailable == false` | Disable SET button; show alert (Req 10.2) |
| Motion permission denied | `CMAuthorizationStatus.denied` | Show "Motion access is required…" alert; keep SET disabled (Req 10.2, 10.3) |
| Permission granted after denial | `scenePhase` transition to `.active` re-checks status | Re-enable detectors (Req 10.4) |
| Calibration buffer too short | `buffer.count < 10` | Show "Motion too short — perform the reload motion again"; retain existing model (Req 7.5) |
| Audio file missing | `WKAudioFilePlayer` init fails | Fall back to haptic-only alert; log error — never crash |
| Unexpected motion update error | `error != nil` in CMMotionManager callback | Log; skip sample; continue tracking |

### Permission Re-check on Foreground

```swift
// In AmmoTrackerApp or AppViewModel
.onChange(of: scenePhase) { newPhase in
    if newPhase == .active {
        motionManager.refreshAuthorizationStatus()
    }
}
```

---

## Testing Strategy

### Unit Tests

| Area | What to test | Approach |
|---|---|---|
| `ShotDetector` | Threshold boundary (2.5g), refractory enforcement, vector magnitude calculation | XCTest, mock `CMDeviceMotion` samples |
| `ReloadDetector` | Default tilt trigger, model matching, refractory enforcement | XCTest, mock attitude values |
| `CalibrationManager` | Buffer minimum length gate, `extractGestureModel` output stability | XCTest |
| `GestureModelStore` | Save/load round-trip, missing key returns nil | XCTest + in-memory UserDefaults substitute |
| `AppViewModel` | Counter bounds, mode transitions, zoom trigger fired on each change | XCTest |

### Property-Based Tests

Using **SwiftCheck** (Swift property-based testing library). Each test runs a minimum of 100 iterations.

**Property 1 — Magazine size always in [1, 99]**
```swift
// Feature: ammo-tracker-watch, Property 1: magazine size always in [1, 99]
property("magazine size always in [1, 99]") <- forAll { (ops: [Bool]) in
    let vm = AppViewModel()
    ops.prefix(500).forEach { inc in
        if inc { vm.incrementMagazineSize() } else { vm.decrementMagazineSize() }
    }
    return vm.magazineSize >= 1 && vm.magazineSize <= 99
}
```

**Property 2 — Button enable state matches size**
```swift
// Feature: ammo-tracker-watch, Property 2: button enable state matches size
property("plus disabled iff size==99, minus disabled iff size==1") <- forAll(Gen<Int>.choose((1, 99))) { size in
    let vm = AppViewModel(magazineSize: size)
    return vm.isPlusEnabled == (size < 99) && vm.isMinusEnabled == (size > 1)
}
```

**Property 3 — SET initialises round counter to magazine size**
```swift
// Feature: ammo-tracker-watch, Property 3: SET initialises round counter to magazine size
property("after tapSet, roundCounter == magazineSize and mode == .tracking") <- forAll(Gen<Int>.choose((1, 99))) { size in
    let vm = AppViewModel(magazineSize: size)
    vm.tapSet()
    return vm.roundCounter == size && vm.appMode == .tracking
}
```

**Property 4 — Zoom animation token increments on every number change**
```swift
// Feature: ammo-tracker-watch, Property 4: zoom animation token increments on every number change
property("after N changes, zoomAnimationToken incremented N times") <- forAll(Gen<Int>.choose((1, 100))) { n in
    let vm = AppViewModel(magazineSize: 50)
    let initial = vm.zoomAnimationToken
    // alternate between increment and decrement to avoid clamping
    (0..<n).forEach { i in
        if i % 2 == 0 { vm.incrementMagazineSize() } else { vm.decrementMagazineSize() }
    }
    return vm.zoomAnimationToken == initial + n
}
```

**Property 5 — Shot detection threshold and counter decrement**
```swift
// Feature: ammo-tracker-watch, Property 5: shot detection threshold and counter decrement
property("above-threshold sample outside refractory decrements counter by 1") <- forAll(Gen<Int>.choose((1, 99))) { initialCount in
    let detector = ShotDetector()
    var shotsFired = 0
    detector.onShotDetected = { shotsFired += 1 }
    // Use a time well past the refractory period
    detector.process(mockMotion(magnitude: 3.0, timestamp: 0))
    return shotsFired == 1
}
// Combined with counter decrement via AppViewModel
property("after one shot from any non-zero counter, counter decrements by 1") <- forAll(Gen<Int>.choose((1, 99))) { count in
    let vm = AppViewModel(magazineSize: count)
    vm.tapSet()
    let before = vm.roundCounter
    vm.recordShot()
    return vm.roundCounter == before - 1
}
```

**Property 6 — Shot refractory prevents double-count**
```swift
// Feature: ammo-tracker-watch, Property 6: shot refractory prevents double-count
property("two above-threshold samples < 500ms apart count as one shot") <- forAll(Gen<Double>.choose((0, 0.499))) { gap in
    let detector = ShotDetector()
    var count = 0
    detector.onShotDetected = { count += 1 }
    let t0: TimeInterval = 0
    detector.process(mockMotion(magnitude: 3.0, timestamp: t0))
    detector.process(mockMotion(magnitude: 3.0, timestamp: t0 + gap))
    return count == 1
}
```

**Property 7 — Any reload event resets counter to magazine size**
```swift
// Feature: ammo-tracker-watch, Property 7: any reload resets counter to magazine size
property("after reload, counter == magazineSize for any prior counter value") <- forAll(Gen<Int>.choose((1, 99))) { size in
    forAll(Gen<Int>.choose((0, size))) { shots in
        let vm = AppViewModel(magazineSize: size)
        vm.tapSet()
        (0..<shots).forEach { _ in vm.recordShot() }
        vm.recordReload()
        return vm.roundCounter == size
    }
}
```

**Property 8 — Reload refractory prevents double-reset**
```swift
// Feature: ammo-tracker-watch, Property 8: reload refractory prevents double-reset
property("two reload gestures within 2s count as one reload") <- forAll(Gen<Double>.choose((0, 1.999))) { gap in
    let detector = ReloadDetector()
    var count = 0
    detector.onReloadDetected = { count += 1 }
    detector.triggerForTest(at: 0)
    detector.triggerForTest(at: gap)
    return count == 1
}
```

**Property 9 — Counter color invariant**
```swift
// Feature: ammo-tracker-watch, Property 9: counter color invariant
property("counterColor is red iff counter <= 1") <- forAll(Gen<Int>.choose((0, 99))) { count in
    let vm = AppViewModel()
    vm.setRoundCounterForTest(count)
    return vm.counterColor == (count <= 1 ? Color.red : Color.white)
}
```

**Property 10 — Calibration buffer minimum length enforcement**
```swift
// Feature: ammo-tracker-watch, Property 10: calibration buffer minimum length enforcement
property("stopAndCommit returns false and model unchanged if < 10 samples") <- forAll(Gen<Int>.choose((0, 9))) { n in
    let store = GestureModelStore(userDefaults: .init(suiteName: UUID().uuidString)!)
    let prevModel = store.load()
    let cm = CalibrationManager()
    cm.startRecording()
    (0..<n).forEach { _ in cm.injectSample(mockMotionSample()) }
    let result = cm.stopAndCommit(store: store)
    return result == false && store.load() == prevModel
}
```

**Property 11 — Gesture model serialisation round-trip**
```swift
// Feature: ammo-tracker-watch, Property 11: gesture model serialisation round-trip
property("save then load returns equal GestureModel") <- forAll { (model: GestureModel) in
    let store = GestureModelStore(userDefaults: .init(suiteName: UUID().uuidString)!)
    store.save(model)
    return store.load() == model
}
// (Requires GestureModel: Arbitrary, Equatable)
```

**Property 12 — STOP preserves magazine size and returns to setup**
```swift
// Feature: ammo-tracker-watch, Property 12: STOP preserves magazine size and returns to setup
property("after tapStop, magazineSize unchanged and mode == .setup") <- forAll(Gen<Int>.choose((1, 99))) { size in
    let vm = AppViewModel(magazineSize: size)
    vm.tapSet()
    vm.tapStop()
    return vm.magazineSize == size && vm.appMode == .setup
}
```

### Integration Tests

- Launch app in simulator, verify `CMMotionManager` permission prompt appears before first `tapSet()`
- Inject simulated motion above 2.5g, verify `roundCounter` decrements
- Verify `.notification` haptic + audio fire together when counter reaches 1

### Manual / Device Tests

- Shot detection accuracy: fire 10 rounds of a known caliber at a range, confirm count is exactly 10
- Reload detection with calibrated vs default gesture
- Zoom animation visual check at 60 fps
- Battery impact over a 20-minute session
