#!/bin/bash
# Build AmmoTracker and install it on the iPhone over USB; the iPhone then passes the
# watch app to the paired Apple Watch. Works from this Mac without a direct Watch link.
# Usage: ./deploy-to-watch.sh
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
# Device UDIDs live in deploy.local (git-ignored), e.g.:
#   IPHONE=<iphone-udid>
#   WATCH=<watch-udid>
[ -f deploy.local ] && source deploy.local
: "${IPHONE:?Set IPHONE (and WATCH) in deploy.local or the environment}"
: "${WATCH:?Set WATCH in deploy.local or the environment}"

# adb (Android TV tools) grabs the iPhone's USB channel if running.
pgrep -q adb && adb kill-server || true

# Re-generate the project if the XcodeGen spec is newer (e.g. new source files).
if [ companion-project.yml -nt AmmoTrackerCompanion.xcodeproj/project.pbxproj ]; then
  xcodegen generate --spec companion-project.yml
fi

echo "▶ Building…"
xcodebuild -project AmmoTrackerCompanion.xcodeproj -scheme AmmoTrackerPhone -configuration Debug \
  -destination "id=$IPHONE" -allowProvisioningUpdates build > /tmp/ammo-deploy.log 2>&1 \
  || { grep -E "error:" /tmp/ammo-deploy.log | sort -u; echo "✗ Build failed (full log: /tmp/ammo-deploy.log)"; exit 1; }

APP=$(ls -dt ~/Library/Developer/Xcode/DerivedData/AmmoTrackerCompanion-*/Build/Products/Debug-iphoneos/AmmoTrackerPhone.app | head -1)
PROFILE=$(security cms -D -i "$APP/Watch/AmmoTracker.app/embedded.mobileprovision")
if ! plutil -extract ProvisionedDevices json -o - - <<<"$PROFILE" | grep -q "$WATCH"; then
  echo "✗ Watch not in signing profile — move ~/Library/Developer/Xcode/UserData/Provisioning Profiles/*ammotracker* aside and retry."
  exit 1
fi
echo "  profile expires: $(plutil -extract ExpirationDate raw - <<<"$PROFILE")"

echo "▶ Installing on iPhone…"
xcrun devicectl device install app --device "$IPHONE" "$APP" > /tmp/ammo-install.log 2>&1 \
  || { tail -5 /tmp/ammo-install.log; echo "✗ Install failed — is the iPhone plugged in and unlocked?"; exit 1; }

echo "✓ Done. The Watch updates automatically within a minute or two."
echo "  If not: iPhone → Watch app → My Watch → Ammo Tracker → Install."
