# Ammo Tracker

A round counter and shot timer for Apple Watch, for practical shooting practice. The watch counts down your magazine as you shoot, resets when you change magazines, and buzzes when you're on your last round. A second page is a shot timer that listens for the range buzzer and times every shot. An iPhone companion app keeps your timer history with charts.

> **Status:** personal project. Detection thresholds come from synthetic tests and early range use, so they may need tuning for your gun and wrist. See [calibration](docs/USER_GUIDE.md#calibration).

## Features

| | |
|---|---|
| **Round counter** | Recoil (wrist accelerometer, 100 Hz) counts down each shot. A segmented ring shows one segment per round in the magazine. |
| **Magazine change detection** | Detects the magazine-change wrist pose and refills the counter. Can also use a quick wrist flick, or you can tap **RELOAD**. |
| **Last-round alert** | Vibrates for 3 seconds when one round is left. Feedback is vibration only, with no sound. |
| **Calibration** | Records your own recoil and magazine-change motion so detection fits your setup. |
| **Stays on screen** | Runs a workout session, so the app stays in front with your wrist down and on Always-On. Nothing is saved to Health. |
| **Shot timer** | Uses the microphone to hear the range buzzer and each shot, then shows total time, first-shot (draw) time, splits and a split chart. |
| **iPhone companion** | Finished timer runs sync from the watch to the iPhone. The iPhone app shows them in a history list with detail charts. |

## Requirements

- Apple Watch with **watchOS 26** or later, paired to an iPhone with **iOS 26** or later
- A Mac with **Xcode 26** or later
- An Apple ID. A **free account works**, so you don't need the paid Apple Developer Program.
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), needed only if you change the project spec

## Quick start

```bash
git clone https://github.com/talroze/ChangeIT.git
cd ChangeIT
open AmmoTrackerCompanion.xcodeproj
```

Then follow **[Deploying without a paid developer account](docs/USER_GUIDE.md#deploying-without-a-paid-apple-developer-account)**. In short: sign in with your Apple ID, pick your Personal Team, change the bundle IDs, enable Developer Mode on the iPhone and Watch, and run the `AmmoTrackerWatch` scheme on your Watch.

To try it without a device, open `AmmoTracker.xcodeproj` and run it on a watchOS Simulator. The simulator shows yellow **Shot** and **Reload** buttons that stand in for the motion sensors.

## Documentation

- **[User guide](docs/USER_GUIDE.md)**: how each feature works, how to use the app at the range, and how to install it with a free Apple ID.

## Project layout

```
AmmoTracker/                  Watch app sources (shared by both Xcode projects)
  AmmoTrackerApp.swift          App entry; pages: round counter | shot timer
  AppViewModel.swift            Counter state, wires detectors + alerts
  CounterView.swift             Setup / tracking UI, segmented ring
  MotionManager.swift           CoreMotion device-motion at 100 Hz
  ShotDetector.swift            Recoil → shot (threshold, re-arm, refractory)
  ReloadDetector.swift          Wrist pose → magazine change
  WristFlickDetector.swift      Forearm twist → magazine change
  CalibrationManager/View       Shot + magazine-change calibration
  GestureModel(Store).swift     Saved calibrations (UserDefaults)
  AlertCoordinator.swift        Haptics (click / success / 3 s last-round buzz)
  SessionKeeper.swift           Workout session (stay on screen) / runtime fallback
  ShotTimer.swift               Shot timer state machine + audio engine
  ShotAudioDetector.swift       Buzzer (tone) + shot (impulse) detection
  ShotTimerView.swift           Shot timer UI, history, split charts
  TimerSession.swift            Run model + storage (shared with iPhone)
  PhoneSync.swift               Sends finished runs to the iPhone
Companion/
  iOS/AmmoTrackerCompanionApp.swift   iPhone app: run history + charts
  Watch-Info.plist, Phone-Info.plist, Watch.entitlements
AmmoTracker.xcodeproj         Watch-only project (simulator / quick dev)
AmmoTrackerCompanion.xcodeproj iPhone + Watch project (for real devices)
companion-project.yml         XcodeGen spec that generates the companion project
deploy-to-watch.sh            Optional CLI build + install via the iPhone
.kiro/specs/                  Original requirements / design spec
```

## Privacy

- Motion data is processed live on the watch and never stored or sent anywhere.
- The shot timer analyzes microphone audio live. Audio is never recorded or stored.
- Nothing is read from or written to Apple Health. The workout session only keeps the app on screen.
- Timer runs go from the watch to your own iPhone over WatchConnectivity and are not uploaded anywhere.

## Safety

Ammo Tracker is a training aid. Always check your firearm's status yourself, and never rely on the counter to know whether a gun is loaded.
