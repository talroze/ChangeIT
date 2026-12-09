# Ammo Tracker: User Guide

1. [How the features work](#how-the-features-work)
2. [Using the app](#using-the-app)
3. [Calibration](#calibration)
4. [Deploying without a paid Apple Developer account](#deploying-without-a-paid-apple-developer-account)
5. [Troubleshooting](#troubleshooting)

---

## How the features work

### Round counter: shot detection

The watch reads the motion sensors 100 times per second and works out the **acceleration magnitude** of your wrist in g (gravity removed).

- A **shot** counts when the acceleration rises past the **trigger threshold**. The default is **2.5 g**; calibration replaces it with your own value.
- Detection fires on the *rising edge* only. After a shot, the signal must fall back below a **re-arm level** (about 1 g) before another shot can count, so one recoil spike counts once.
- A **0.15 s refractory window** after each shot blocks double counts while still catching fast splits (about 0.2 s).
- Each shot takes one round off the counter, with a light **click** vibration. At **0** the screen shows **EMPTY** and later shots are ignored.

### Last-round alert

When the counter reaches **1**, the watch **vibrates for about 3 seconds** with a chain of strong pulses (watchOS has no continuous-vibration API) and shows **LAST** in red. A magazine change, automatic or manual, stops the vibration at once. The app makes no sounds; all feedback is vibration.

> Tip: watchOS haptics play a faint system tone unless **Silent Mode** is on (Control Center → bell icon).

### Magazine change detection

You can refill the counter in three ways:

| Method | How it works |
|---|---|
| **Magazine-change pose** | When tracking starts, the app records your wrist's neutral angle. A magazine change counts when your wrist tilts **about 90°** away from that angle (pitch/roll). If you calibrated a magazine change, the app instead matches the pose you recorded, within a tolerance. Turning in place (yaw) is ignored. Reloads can't repeat within 2 seconds. |
| **Wrist flick** (optional) | A quick forearm **twist away and back** within about 0.45 s. To avoid confusing it with recoil, it is ignored for 0.6 s after a shot and whenever acceleration is high. Turn it on or off in ⚙ → *Wrist flick = reload* (on by default). |
| **RELOAD button** | Tap it on the tracking screen. |

Each reload sets the counter back to the full magazine size and plays a **success** vibration.

### Staying on screen

While tracking, or while the shot timer is listening, the app starts a **workout session**. This keeps Ammo Tracker in front: raising your wrist shows the counter instead of the watch face, the Always-On display shows it dimmed, and there is no time limit. **No workout and no health data are saved.** The session only keeps the app awake.

If you deny Health access, the app falls back to a background session that runs for up to **1 hour**. Counting continues, but the watch may show the watch face when you raise your wrist. When that hour runs out, tracking stops cleanly.

### Shot timer

The second page (swipe left) is a microphone shot timer.

- **Buzzer detection:** the app listens for a steady **tone between 1.5 and 5 kHz lasting at least 150 ms**, which is what typical range timers sound like. Timing starts at the buzzer.
- **Shot detection:** the app looks for a sharp jump in loudness, about **6× the background level** and close to full scale, in 5 ms steps. Detections within 70 ms of each other are merged, and nothing counts as a shot while the buzzer tone is still sounding.
- **Auto-stop:** the run ends **20 s after the last shot**, or when you tap **STOP**. If the timer is armed and no buzzer comes within 3 minutes, it disarms to save battery.
- **Results:** shot count, total time, first shot (the *draw* time when started by the buzzer), best and average split, a split bar chart, and a per-shot list.
- **History:** the watch keeps your last 100 runs. Every finished run is also sent to the iPhone app.

> Known limit: the microphone also hears shots from shooters next to you. For the cleanest results, use it when you're alone on the bay.

Audio is analyzed live and never recorded.

### iPhone companion app

The iPhone app installs the watch app and receives your shot-timer runs automatically through WatchConnectivity, even if the iPhone app is closed. It shows:

- a list of runs (date, shots, first shot, best split, total)
- a detail screen with split and timeline charts and every shot's time
- swipe-to-delete

---

## Using the app

### Pages

The app opens with a 2-second splash that shows the version number, then the **round counter**. **Swipe left** to reach the **shot timer**, and swipe right to go back.

### Round counter

**1. Set the magazine size (setup screen)**

- Turn the **Digital Crown**, or tap the red **−** and green **+** buttons. The range is 1–99, and the app remembers your choice.
- The ring shows one segment per round for magazines up to 40 rounds, and a continuous arc above that.

**2. Start tracking**

- Tap **SET**, tap the big number, or **double-tap** your thumb and finger (on Apple Watch Series 9 / Ultra 2 and later).
- The first time, allow **Motion** and **Health** access. Health access is what keeps the app on screen; nothing is saved.

**3. Shoot**

- The counter drops with each shot. The ring turns red and the watch vibrates at the last round.
- Change magazines with the calibrated pose, a wrist flick, or **RELOAD**.

**4. Finish**

- Tap **STOP** to return to setup. Motion tracking and the workout session end.

### Shot timer

1. Swipe left to **Shot Timer**.
2. Tap **Arm**, or double-tap. The screen shows *Listening for buzzer…*. Tap **Cancel** to disarm.
   - Or tap **Start now (no buzzer)** for dry fire. Timing starts at once, with a vibration.
3. When the buzzer sounds, the watch vibrates and the live screen shows the clock, **SHOTS**, the last **SPLIT**, the **FIRST** shot time, and a live split chart.
4. The run ends 20 s after your last shot, or when you tap **STOP** or double-tap. The results screen opens. Tap **Done** to close it.
5. **Last run** and **History** appear on the timer page. In History, swipe a run to delete it.
6. Open the iPhone app to see the same runs on a bigger screen.

### Settings (⚙ on the setup screen)

- **Shot**: calibrate recoil. The row shows the active trigger level.
- **Magazine change**: calibrate the reload pose.
- **Wrist flick = reload**: on/off toggle.
- **Reset to defaults**: deletes both calibrations.

---

## Calibration

Calibrate with your actual gun, grip and watch position, because the default thresholds are only a starting point.

Both calibrations follow the same steps:

1. Open **⚙**, then tap **Shot** or **Magazine change**.
2. A **3-second countdown** runs (*Get ready*).
3. **One buzz** means recording has started (2.5 s, **REC**). Fire one shot, or do one magazine change.
4. **Two buzzes** mean recording has stopped.
5. The result screen shows ✓ (saved) or ✗ (try again).

| Calibration | What's stored |
|---|---|
| **Shot** | Your peak recoil. The trigger level is set to **55 % of the peak**, kept between 1.5 g and 6 g. If the peak is below 1.5 g, the recording is rejected. |
| **Magazine change** | The wrist pose (pitch/roll) at the furthest point of your reload, plus a tolerance of about 40 % of the swing. If the movement is too small, the recording is rejected. |

New calibrations take effect immediately. If you get missed shots, recalibrate **Shot** with a lighter-recoiling load. If you get extra counts, recalibrate it with your hardest-recoiling load.

---

## Deploying without a paid Apple Developer account

You can install the app on your own iPhone and Watch with a **free Apple ID**, which Xcode calls a *Personal Team*. You don't need the $99/year Apple Developer Program.

**Free-account limits:**

- Installed apps **expire after 7 days**. Reconnect and press Run again each week; your data is kept.
- At most **3 free-signed apps** per device, and a limited number of new bundle IDs per week.
- No TestFlight or App Store distribution; it installs only on your own registered devices.

### 1. Prepare the Mac

1. Install **Xcode 26+** from the Mac App Store and open it once so it installs its components.
2. In **Xcode → Settings → Accounts**, click **+** and choose **Apple ID**, then sign in. A team called *"Your Name (Personal Team)"* appears.
3. Get the code:
   ```bash
   git clone https://github.com/talroze/ChangeIT.git
   cd ChangeIT
   open AmmoTrackerCompanion.xcodeproj
   ```

### 2. Make the project yours

Bundle IDs must be unique across Apple, so change the ones in the repo to your own.

In Xcode, select the **AmmoTrackerCompanion** project, then for **each** target:

| Target | Signing & Capabilities → Team | Bundle Identifier |
|---|---|---|
| `AmmoTrackerPhone` | *Your Name (Personal Team)* | `com.<yourname>.ammotracker` |
| `AmmoTrackerWatch` | *Your Name (Personal Team)* | `com.<yourname>.ammotracker.watchkitapp` |

Leave **Automatically manage signing** checked. The watch ID **must** be the phone ID plus `.watchkitapp`.

Then open `Companion/Watch-Info.plist` and set **`WKCompanionAppBundleIdentifier`** to your phone bundle ID (`com.<yourname>.ammotracker`).

> **Using XcodeGen instead?** Edit `companion-project.yml`: set `DEVELOPMENT_TEAM` to your team ID (from Xcode → Settings → Accounts → your team, or the Signing pane), set both `PRODUCT_BUNDLE_IDENTIFIER` values, and set `WKCompanionAppBundleIdentifier`. Then run `xcodegen generate --spec companion-project.yml`. Regenerating overwrites manual changes in the `.xcodeproj`, so pick one approach.

### 3. Enable Developer Mode on both devices

1. Connect the **iPhone** to the Mac with a cable, unlock it, and tap **Trust**.
2. iPhone: **Settings → Privacy & Security → Developer Mode → On**. The iPhone restarts; confirm when it asks.
3. Keep the Watch on your wrist or on its charger, unlocked, near the iPhone.
4. Watch: **Settings → Privacy & Security → Developer Mode → On**. The Watch restarts. If the option is missing, open **Xcode → Window → Devices and Simulators** with the iPhone connected and wait for the Watch to appear; that makes the option show up.
5. In **Devices and Simulators**, wait until both the iPhone and the Watch appear and finish *"Preparing…"*. The first time, the Watch can take 5–15 minutes. Keep it unlocked and on Wi-Fi, on the same network as the Mac.

### 4. Install on the Watch

1. In the Xcode toolbar, pick the scheme **`AmmoTrackerWatch`** and your **Apple Watch** as the run destination.
2. Press **⌘R (Run)**. This first run also **registers your Watch** with your Personal Team; without it the app won't launch on the Watch.
   - If Xcode reports a signing error, open the target's **Signing & Capabilities** tab and click **Try Again**. Registration can take a moment.
3. On first launch, the Watch may say the developer is untrusted. Approve your Apple ID under **Settings → General → VPN & Device Management** on the iPhone (and on the Watch if prompted), then launch the app again.
4. Allow **Motion**, **Health** and, for the shot timer, **Microphone** access when asked.

### 5. Install the iPhone companion (optional, for timer history)

1. Pick the scheme **`AmmoTrackerPhone`** and your **iPhone** as the destination.
2. Press **⌘R**. The iPhone app installs, with the watch app inside it.
3. On the iPhone, approve the developer under **Settings → General → VPN & Device Management** if asked.

> Installing straight to the Watch (step 4) is the most reliable way to install or update the watch app. Passing it through the iPhone's Watch app sometimes fails silently with a free team.

### 6. Every 7 days

Free-signed apps stop launching after 7 days. Connect the iPhone, open the project, and press **⌘R** again on each scheme. Saved calibrations and timer history survive a reinstall.

### Optional: command-line deploy (`deploy-to-watch.sh`)

After the steps above have worked once, `deploy-to-watch.sh` can rebuild and install through the iPhone without opening Xcode:

1. Find the UDIDs in **Xcode → Devices and Simulators** (the *Identifier* field), then create a git-ignored file named `deploy.local`:
   ```bash
   IPHONE=<iphone-udid>
   WATCH=<watch-udid>
   ```
2. Run `./deploy-to-watch.sh`. It builds `AmmoTrackerPhone` with `-allowProvisioningUpdates`, checks that your Watch is in the signing profile, and installs to the iPhone. The Watch then updates within a minute or two; if it doesn't, open the iPhone **Watch** app → **My Watch** → **Ammo Tracker** → **Install**.

### Simulator only (no devices needed)

Open **`AmmoTracker.xcodeproj`**, choose an **Apple Watch** simulator, and press **⌘R**. The simulator doesn't need signing. Yellow **Shot** / **Reload** buttons replace the motion sensors, and **Arm** plays a simulated timer run.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| App icon shows on the Watch but won't open / *"integrity could not be verified"* | The Watch isn't registered to your team. Run the **`AmmoTrackerWatch`** scheme straight on the Watch (step 4), or the app has passed its 7 days; run it again. |
| Xcode can't see the Watch | Unlock the Watch, put it on the charger, use the same Wi-Fi as the Mac, turn on Developer Mode, and reconnect the iPhone by cable. On some company networks the Watch never shows up; use a home network. |
| *"Failed to register bundle identifier"* | That ID is taken. Pick a different `com.<yourname>…` ID for **both** targets, and update `WKCompanionAppBundleIdentifier` to match. |
| Using two Macs with the same Apple ID | Each Mac that creates a development certificate can revoke the other Mac's certificate. Do all signing on one Mac. |
| Shots missed / extra counts | Recalibrate **Shot** (see [Calibration](#calibration)). Wear the watch snug, on the wrist of your strong hand. |
| Reloads not detected / false reloads | Recalibrate **Magazine change**, or turn **Wrist flick** off and use **RELOAD**. |
| Watch shows the watch face when you raise your wrist | Health access was denied, so the app is in the 1-hour fallback. Enable it under Watch **Settings → Health → Data Access & Devices → Ammo Tracker**. |
| Shot timer doesn't start on the buzzer | Check Microphone permission. Very quiet or unusual buzzers may not register; use **Start now** instead. |
| Runs don't appear on the iPhone | Install the iPhone companion with the **same Team and matching bundle IDs**, and open it once. Runs that were already sent arrive when the devices next connect. |
