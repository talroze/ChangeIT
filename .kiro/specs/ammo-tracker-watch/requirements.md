# Requirements Document

## Introduction

AmmoTracker Watch is an Apple Watch application designed to assist competitive shooters during live-fire sessions. The app counts rounds fired by detecting recoil-like wrist movements via the watch's motion sensors, alerts the shooter when a magazine change is imminent, and automatically resets the counter when a reload gesture is detected. A calibration flow allows shooters to teach the app their personal reload motion for reliable detection.

The application targets Apple Watch models with a rectangular screen (Series 4 and later). It replaces manual mental counting, letting the shooter focus on accuracy and situational awareness.

---

## Glossary

- **App**: The AmmoTracker Watch watchOS application.
- **Counter_Screen**: The primary view shown after launch, used for magazine size setup and (after SET) for shot tracking.
- **Magazine_Size**: The total number of rounds in a full magazine, configurable by the user (1–99).
- **Round_Counter**: The displayed integer representing rounds remaining in the current magazine.
- **Digital_Crown**: The rotating physical input dial on the Apple Watch.
- **Shot_Detector**: The motion-processing subsystem that classifies a sharp, short wrist acceleration as a fired shot.
- **Reload_Detector**: The motion-processing subsystem that classifies a calibrated tilt gesture as a magazine reload.
- **Haptic_Alert**: A tactile notification delivered via the watch's Taptic Engine.
- **Audio_Alert**: An audible notification delivered via the watch's speaker.
- **Calibration_Screen**: A secondary view where the user records a custom reload gesture.
- **Gesture_Model**: The stored motion signature recorded during calibration and used by the Reload_Detector for matching.
- **Zoom_Animation**: A brief scale-up-then-return animation applied to the Round_Counter display on each value change.

---

## Requirements

### Requirement 1: Magazine Size Setup Screen

**User Story:** As a competitive shooter, I want to set my magazine size before a session, so that the counter starts at the correct round count.

#### Acceptance Criteria

1. WHEN the App launches, THE Counter_Screen SHALL display the current Magazine_Size as a large number occupying 60% of the watch face width, centered horizontally and vertically.
2. THE Counter_Screen SHALL display a plus (+) button and a minus (−) button flanking the Magazine_Size number on the left and right sides respectively.
3. WHEN the Digital_Crown is rotated clockwise, THE Counter_Screen SHALL increment the Magazine_Size by one per detent step, clamping at 99. WHEN rotated counter-clockwise, THE Counter_Screen SHALL decrement the Magazine_Size by one per detent step, clamping at 1.
4. WHEN the plus (+) button is tapped and Magazine_Size is less than 99, THE Counter_Screen SHALL increment the Magazine_Size by one.
5. WHEN the minus (−) button is tapped and Magazine_Size is greater than 1, THE Counter_Screen SHALL decrement the Magazine_Size by one.
6. IF Magazine_Size equals 99, THEN THE Counter_Screen SHALL disable and visually dim the plus (+) button so it is not interactive.
7. IF Magazine_Size equals 1, THEN THE Counter_Screen SHALL disable and visually dim the minus (−) button so it is not interactive.
8. WHEN the Magazine_Size changes by any input method, THE Counter_Screen SHALL immediately play the Zoom_Animation on the Magazine_Size number.
9. THE Counter_Screen SHALL display a SET button below the Magazine_Size controls, clearly labeled "SET".
10. THE Counter_Screen SHALL display a tappable calibration button to the left of the plus/minus area. WHEN the calibration button is tapped, THE App SHALL navigate to the Calibration_Screen.
11. WHEN the SET button is tapped, THE App SHALL transition from setup mode to tracking mode, initializing the Round_Counter to the current Magazine_Size value.

---

### Requirement 2: Number Change Zoom Animation

**User Story:** As a shooter, I want clear visual feedback when the magazine size changes, so that I can confirm my input without looking away from the controls.

#### Acceptance Criteria

1. WHEN the Magazine_Size changes, THE Zoom_Animation SHALL scale the Magazine_Size number from its default scale of 1.0 up to 1.5× its default size and then return to 1.0× within a total duration of 300 milliseconds.
2. IF the Magazine_Size changes while the Zoom_Animation is already playing, THEN THE Zoom_Animation SHALL restart from the beginning of the scale-up phase, discarding the in-progress animation.
3. WHILE the Zoom_Animation is playing, THE Counter_Screen SHALL remain fully interactive, meaning increment, decrement, and mode-change inputs SHALL be accepted and processed normally.

---

### Requirement 3: Session Start

**User Story:** As a shooter, I want to confirm my magazine size and start the shot-tracking session with one tap, so that the transition to active tracking is fast.

#### Acceptance Criteria

1. WHEN the SET button is tapped in setup mode, THE App SHALL transition the Counter_Screen to tracking mode within 200 milliseconds.
2. WHEN tracking mode begins, THE Round_Counter SHALL equal the Magazine_Size value that was set at the time the SET button was tapped.
3. WHEN tracking mode begins, THE Shot_Detector SHALL begin processing device motion data within one sampling interval (≤ 20 ms at 50 Hz).
4. WHEN tracking mode begins, THE Reload_Detector SHALL begin processing device motion data within one sampling interval (≤ 20 ms at 50 Hz).
5. IF CoreMotion permission has not been granted, THEN THE App SHALL NOT transition to tracking mode and SHALL display the motion access error message defined in Requirement 10.

---

### Requirement 4: Shot Detection

**User Story:** As a shooter, I want the app to automatically count each round I fire, so that I do not have to manually track my shots during a stage.

#### Acceptance Criteria

1. WHILE tracking mode is active, THE Shot_Detector SHALL sample device motion (CMDeviceMotion userAcceleration) at a minimum frequency of 50 Hz (one sample every 20 ms or less).
2. WHEN the Shot_Detector measures a userAcceleration vector magnitude exceeding 2.5 g within a single sample, THE Shot_Detector SHALL classify the event as a fired shot, subject to the refractory interval in criterion 5.
3. WHEN a shot is classified and Round_Counter is greater than 0, THE Round_Counter SHALL decrement by one.
4. WHEN a shot is classified and the resulting Round_Counter is greater than 1, THE App SHALL deliver a click Haptic_Alert (WKHapticType.click) within 50 ms of classification.
5. THE Shot_Detector SHALL enforce a minimum refractory interval of 500 milliseconds after each shot classification, during which no additional shot classification SHALL occur regardless of sensor input.
6. IF Round_Counter is 0 when a shot event is evaluated, THEN THE Round_Counter SHALL remain at 0 and no Haptic_Alert SHALL be delivered.

---

### Requirement 5: Low-Ammunition Alert

**User Story:** As a shooter, I want a clear alert when only one round remains, so that I can prepare for a magazine change without taking my eyes off the target.

#### Acceptance Criteria

1. WHEN the Round_Counter decrements to 1, THE App SHALL deliver a Haptic_Alert using WKHapticType.notification within 50 ms of the decrement.
2. WHEN the Round_Counter decrements to 1, THE App SHALL play an Audio_Alert at the device's current volume level using WKAudioFilePlayer or a system sound, so that it is audible at arms' length in an outdoor environment.
3. WHILE the Round_Counter equals 1, THE Counter_Screen SHALL display the number in red (system red color) to distinguish it from the neutral white display used for counts greater than 1.
4. WHEN the Round_Counter decrements to 1, THE Haptic_Alert and Audio_Alert SHALL both be delivered in the same event cycle so that neither is delayed relative to the other by more than 50 ms.

---

### Requirement 6: Reload Detection and Counter Reset

**User Story:** As a shooter, I want the app to detect when I change magazines and automatically reset the counter, so that tracking continues seamlessly after a reload.

#### Acceptance Criteria

1. WHILE tracking mode is active, THE Reload_Detector SHALL continuously evaluate device motion against the stored Gesture_Model at each sampling interval.
2. WHEN the Reload_Detector determines that the device motion matches the Gesture_Model within the calibrated tolerance, THE Round_Counter SHALL reset to the configured Magazine_Size.
3. WHEN the Round_Counter resets via reload detection, THE App SHALL deliver a confirmation Haptic_Alert using WKHapticType.success within 50 ms of the reset.
4. IF no Gesture_Model has been calibrated, THEN THE Reload_Detector SHALL use a default tilt detection algorithm that triggers a reset when the device attitude pitch or roll exceeds 90 degrees from the neutral tracking position.
5. WHEN the Round_Counter resets via reload detection, THE Shot_Detector SHALL immediately resume shot classification, respecting only the standard refractory interval.
6. THE Reload_Detector SHALL enforce a minimum interval of 2 seconds between consecutive reload detections to prevent false re-triggers of the reload gesture.

---

### Requirement 7: Reload Gesture Calibration

**User Story:** As a shooter, I want to calibrate the reload gesture to match my personal technique, so that the app reliably detects my specific reload motion without false triggers.

#### Acceptance Criteria

1. WHEN the calibration button on the Counter_Screen is tapped, THE App SHALL navigate to the Calibration_Screen.
2. THE Calibration_Screen SHALL display instructional text stating "Perform your reload motion, then tap SET" prominently above the SET button.
3. WHEN the Calibration_Screen becomes visible, THE App SHALL begin recording CMDeviceMotion data at 50 Hz into a temporary motion buffer.
4. THE Calibration_Screen SHALL display a SET button. WHEN the SET button is tapped, THE App SHALL stop recording and store the buffered motion data as the Gesture_Model, replacing any previously stored Gesture_Model.
5. IF the SET button is tapped and the motion buffer contains fewer than 10 samples (less than 200 ms of data), THEN THE App SHALL display an error message "Motion too short — perform the reload motion again" and SHALL NOT update the Gesture_Model.
6. WHEN the Gesture_Model is successfully stored, THE App SHALL navigate back to the Counter_Screen within 200 ms.
7. IF the user navigates away from the Calibration_Screen without tapping SET (e.g., via Digital Crown or back gesture), THE App SHALL discard the temporary motion buffer and retain the previous Gesture_Model unchanged.

---

### Requirement 8: Round_Counter Display During Tracking

**User Story:** As a shooter, I want the remaining round count to be prominently displayed at all times during a session, so that I can read it with a quick glance.

#### Acceptance Criteria

1. WHILE tracking mode is active, THE Counter_Screen SHALL display the Round_Counter as a large number occupying 60% of the watch face width, centered horizontally and vertically.
2. WHILE the Round_Counter is greater than 1, THE Counter_Screen SHALL display the number in white (system white color).
3. WHEN the Round_Counter transitions to 1, THE Counter_Screen SHALL change the number color from white to red within one rendering frame (≤ 16 ms).
4. WHILE the Round_Counter equals 0, THE Counter_Screen SHALL display the number in red and SHALL display a secondary label "EMPTY" below the counter number.

---

### Requirement 9: Manual Reset and Session Stop

**User Story:** As a shooter, I want to manually reset the counter or stop the session at any time, so that I can correct a missed detection or end the session cleanly.

#### Acceptance Criteria

1. WHILE tracking mode is active, THE Counter_Screen SHALL display a tappable "RELOAD" button that is visually distinct from the Round_Counter display.
2. WHEN the RELOAD button is tapped, THE Round_Counter SHALL reset to the configured Magazine_Size within one rendering frame (≤ 16 ms), and THE App SHALL deliver a confirmation Haptic_Alert using WKHapticType.success.
3. WHILE tracking mode is active, THE Counter_Screen SHALL display a tappable "STOP" button.
4. WHEN the STOP button is tapped, THE Shot_Detector SHALL cease processing motion data within one sampling interval (≤ 20 ms).
5. WHEN the STOP button is tapped, THE Reload_Detector SHALL cease processing motion data within one sampling interval (≤ 20 ms).
6. WHEN the STOP button is tapped, THE App SHALL transition back to setup mode on the Counter_Screen, retaining the previously configured Magazine_Size so the user does not need to re-enter it.

---

### Requirement 10: Motion Data Access

**User Story:** As a developer, I want the app to request only the motion permissions it needs, so that the app complies with watchOS privacy requirements.

#### Acceptance Criteria

1. THE App SHALL request access to CoreMotion device motion (CMMotionManager) before the first time any motion-based detection is initiated, displaying the system permission prompt if not yet granted.
2. IF the user denies motion access, THEN THE App SHALL display an informational alert with the message "Motion access is required to detect shots and reloads. Please enable it in Settings." and a button to dismiss the alert.
3. IF the user denies motion access, THEN THE Shot_Detector and Reload_Detector SHALL remain inactive and THE SET button SHALL be disabled until access is granted.
4. WHEN the user grants motion access after a previous denial (via system Settings), THE App SHALL detect the permission change on next foreground activation and enable the Shot_Detector and Reload_Detector accordingly.
