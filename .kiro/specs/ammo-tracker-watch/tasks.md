# Implementation Plan: AmmoTracker Watch

## Overview

Incrementally refactor and extend the existing `AmmoTracker` codebase to match the full design specification. Each task builds directly on the previous one: first the data layer and core observable types, then detectors, then the alert subsystem, then the calibration flow, and finally the UI refactor that wires everything together.

## Tasks

- [x] 1. Define core data models and enums
  - [x] 1.1 Create `GestureModel.swift` with `Codable` struct (fields: `peakPitch`, `peakRoll`, `peakYaw`, `toleranceRadius`, `sampleCount`, `recordedAt`) and make it `Equatable`
    - Add `Arbitrary` conformance stub (empty, to be filled in by property test task) so the file compiles
    - _Requirements: 7.4, 6.2_
  - [x] 1.2 Create `AppMode.swift` with `enum AppMode: String, Codable { case setup, tracking }`
    - _Requirements: 3.1, 9.6_

- [x] 2. Implement `GestureModelStore`
  - [x] 2.1 Create `GestureModelStore.swift` — `UserDefaults`-backed persistence using `JSONEncoder`/`JSONDecoder`; expose `save(_:)`, `load() -> GestureModel?`, `clear()`; accept an injectable `UserDefaults` instance for testability
    - _Requirements: 7.4, 7.7_
  - [ ]* 2.2 Write property test for `GestureModelStore` round-trip (Property 11)
    - **Property 11: Gesture model serialisation round-trip**
    - **Validates: Requirements 7.4, 7.7**
    - Add `GestureModel: Arbitrary` conformance in `GestureModelArbitrary.swift`; use a fresh `UserDefaults` suite per iteration

- [x] 3. Refactor `MotionManager`
  - [x] 3.1 Rewrite `MotionManager.swift` to the design interface: remove shot detection logic and `rotationThreshold`; expose `startUpdates(handler:)` / `stopUpdates()` streaming `CMDeviceMotion` on a dedicated serial `OperationQueue`; add `@Published var authorizationStatus: CMAuthorizationStatus` and `requestAuthorization(completion:)` / `refreshAuthorizationStatus()`; keep `isAvailable` computed property
    - _Requirements: 4.1, 6.1, 10.1, 10.2, 10.3, 10.4_

- [x] 4. Implement `ShotDetector`
  - [x] 4.1 Create `ShotDetector.swift` with acceleration-only magnitude check (`√(x²+y²+z²) > 2.5g`), 500 ms refractory enforcement, and `onShotDetected` callback; expose `process(_:)` taking `CMDeviceMotion`
    - Remove rotation rate check from former `MotionManager` logic
    - _Requirements: 4.2, 4.3, 4.5_
  - [ ]* 4.2 Write property test for shot detection threshold (Property 5)
    - **Property 5: Shot detection threshold and counter decrement**
    - **Validates: Requirements 4.2, 4.3, 4.6**
    - Mock `CMDeviceMotion` via a helper struct or subclass that exposes controllable `userAcceleration`
  - [ ]* 4.3 Write property test for shot refractory (Property 6)
    - **Property 6: Shot refractory prevents double-count**
    - **Validates: Requirements 4.5**

- [x] 5. Implement `ReloadDetector`
  - [x] 5.1 Create `ReloadDetector.swift` with 2-second reload refractory, optional `GestureModel`-based Euclidean attitude matching, 90° tilt fallback when no model is stored, and `onReloadDetected` callback; expose `process(_:)` and a test helper `triggerForTest(at:)`
    - _Requirements: 6.1, 6.2, 6.4, 6.5, 6.6_
  - [ ]* 5.2 Write property test for reload refractory (Property 8)
    - **Property 8: Reload refractory prevents double-reset**
    - **Validates: Requirements 6.6**

- [x] 6. Implement `AlertCoordinator`
  - [x] 6.1 Create `AlertCoordinator.swift`; implement `shotAlert(counter:)` (`.click` for count > 1, `.notification` + `WKAudioFilePlayer` audio for count == 1), `reloadAlert()` (`.success`), and `manualReloadAlert()` (`.success`); both haptic and audio MUST be dispatched in the same method call; fall back to haptic-only if audio file is missing
    - Bundle a short `.wav` file named `low_ammo.wav` in the Xcode target for the audio alert
    - _Requirements: 4.4, 5.1, 5.2, 5.4, 6.3, 9.2_

- [x] 7. Implement `AppViewModel`
  - [x] 7.1 Create `AppViewModel.swift`; declare all `@Published` properties (`magazineSize`, `roundCounter`, `appMode`, `zoomAnimationToken`, `motionPermissionDenied`, `isPlusEnabled`, `isMinusEnabled`, `counterColor`); wire `ShotDetector.onShotDetected` → `recordShot()` and `ReloadDetector.onReloadDetected` → `recordReload()`; implement `incrementMagazineSize()`, `decrementMagazineSize()`, `setMagazineSize(_:)`, `tapSet()`, `tapStop()`, `tapManualReload()`, `recordShot()`, `recordReload()`
    - Persist `magazineSize` to `UserDefaults` key `"ammotracker.magazineSize"` so it survives restarts
    - `tapSet()` must call `motionManager.requestAuthorization` first; only start detectors if permission granted
    - `counterColor` returns `.red` when `roundCounter <= 1`, otherwise `.white`
    - _Requirements: 1.3, 1.4, 1.5, 1.6, 1.7, 1.11, 3.1, 3.2, 4.3, 4.6, 6.2, 9.2, 9.4, 9.5, 9.6_
  - [ ]* 7.2 Write property test for magazine size bounds (Property 1)
    - **Property 1: Magazine size always in [1, 99]**
    - **Validates: Requirements 1.3, 1.4, 1.5, 1.6, 1.7**
  - [ ]* 7.3 Write property test for button enable state (Property 2)
    - **Property 2: Button enable state matches size**
    - **Validates: Requirements 1.6, 1.7**
  - [ ]* 7.4 Write property test for SET initialisation (Property 3)
    - **Property 3: SET initialises round counter to magazine size**
    - **Validates: Requirements 1.11, 3.1, 3.2**
  - [ ]* 7.5 Write property test for zoom animation token (Property 4)
    - **Property 4: Zoom animation token increments on every number change**
    - **Validates: Requirements 1.8, 2.1, 2.2**
  - [ ]* 7.6 Write property test for reload counter reset (Property 7)
    - **Property 7: Any reload event resets counter to magazine size**
    - **Validates: Requirements 6.2, 9.2**
  - [ ]* 7.7 Write property test for counter color invariant (Property 9)
    - **Property 9: Counter color invariant**
    - **Validates: Requirements 5.3, 8.2, 8.3, 8.4**
  - [ ]* 7.8 Write property test for STOP behaviour (Property 12)
    - **Property 12: STOP preserves magazine size and returns to setup**
    - **Validates: Requirements 9.4, 9.5, 9.6**

- [x] 8. Checkpoint — Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 9. Implement `CalibrationManager`
  - [x] 9.1 Create `CalibrationManager.swift` as `ObservableObject`; implement `startRecording()` (subscribes to `MotionManager` stream into a local buffer), `stopAndCommit(store:) -> Bool` (validates ≥ 10 samples, extracts `GestureModel` via peak-attitude algorithm, saves to store, returns `false` + sets `errorMessage` on failure), and `discard()`; expose injectable `injectSample(_:)` helper for tests
    - Peak extraction: find sample with largest Euclidean attitude deviation from the first sample; tolerance = 1.5 × median deviation
    - _Requirements: 7.3, 7.4, 7.5, 7.6, 7.7_
  - [ ]* 9.2 Write property test for calibration buffer minimum length (Property 10)
    - **Property 10: Calibration buffer minimum length enforcement**
    - **Validates: Requirements 7.5**

- [x] 10. Refactor `ContentView` into `CounterView` and add `CalibrationView`
  - [x] 10.1 Rename `ContentView.swift` to `CounterView.swift` and refactor the view to use `@StateObject var viewModel: AppViewModel`; implement setup mode layout (large `magazineSize` number at 60% screen width, ± buttons, calibration `NavigationLink` button, Digital Crown binding via `setMagazineSize(_:)`, SET button disabled when `motionPermissionDenied`); implement tracking mode layout (large `roundCounter` at 60% screen width coloured by `counterColor`, "EMPTY" label when `roundCounter == 0`, RELOAD button, STOP button); attach zoom animation via `.onChange(of: viewModel.zoomAnimationToken)` pattern from the design
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.6, 1.7, 1.8, 1.9, 1.10, 1.11, 2.1, 2.2, 2.3, 3.1, 8.1, 8.2, 8.3, 8.4, 9.1, 9.3_
  - [x] 10.2 Create `CalibrationView.swift`; display "Perform your reload motion, then tap SET" instruction text; show SET button that calls `calibrationManager.stopAndCommit(store:)`; show `errorMessage` when non-nil; on successful commit navigate back automatically; on disappear without SET call `calibrationManager.discard()`
    - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6, 7.7_

- [x] 11. Update `AmmoTrackerApp` entry point
  - [x] 11.1 Rewrite `AmmoTrackerApp.swift` to inject `AppViewModel` as a `@StateObject` into `CounterView`; add `scenePhase` observer that calls `motionManager.refreshAuthorizationStatus()` on `.active` and shows the motion access denied alert when `viewModel.motionPermissionDenied` is true; update Xcode project references so `ContentView` is removed and `CounterView` + `CalibrationView` are included in the build target
    - _Requirements: 10.1, 10.2, 10.3, 10.4_

- [x] 12. Final checkpoint — Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP; SwiftCheck is the recommended property-testing library
- Each task references specific requirements for traceability
- `CMDeviceMotion` cannot be instantiated directly in tests; use a lightweight mock wrapper or a testable struct that mirrors the relevant fields
- All haptic + audio calls must remain on the main thread; detector callbacks dispatch to `.main` before calling into `AppViewModel`
- The `low_ammo.wav` audio file must be added to the Xcode target's bundle resources manually in Xcode
- Property tests use isolated `UserDefaults` suites (via `UserDefaults(suiteName: UUID().uuidString)`) to avoid polluting the real store

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2"] },
    { "id": 1, "tasks": ["2.1", "3.1"] },
    { "id": 2, "tasks": ["2.2", "4.1", "5.1"] },
    { "id": 3, "tasks": ["4.2", "4.3", "5.2", "6.1"] },
    { "id": 4, "tasks": ["7.1"] },
    { "id": 5, "tasks": ["7.2", "7.3", "7.4", "7.5", "7.6", "7.7", "7.8", "9.1"] },
    { "id": 6, "tasks": ["9.2", "10.1", "10.2"] },
    { "id": 7, "tasks": ["11.1"] }
  ]
}
```
