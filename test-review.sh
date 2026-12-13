#!/usr/bin/env bash
# Run from a Mac with Xcode selected. Keep each run's result bundle intact.
set -euo pipefail
cd "$(dirname "$0")"
# Xcode 16.4's simulator WebKit overlay needs a test-only target of 18.4 or newer.
# Keep the release and device builds at iOS 17.
target=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
devices = json.load(sys.stdin)["devices"]
for version in ("18-5", "18-4", "18-6", "26-0", "26-1", "26-2"):
    matches = [d for key, items in devices.items() if key.endswith("iOS-"+version)
               for d in items if d["name"].startswith("iPhone")]
    if matches:
        print(matches[0]["udid"])
        break')
if [ -z "$target" ]; then
  echo 'Нет доступного симулятора iPhone. Установите среду iOS в Xcode.'
  exit 1
fi
dest="build/review-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$dest"
xcrun simctl boot "$target" || true
xcrun simctl bootstatus "$target" -b
report() {
  local failure=$?
  trap - ERR
  set +e
  xcrun simctl spawn "$target" log show --style compact --last 12m --predicate 'process == "Synapse"' | grep -Ei 'fatal|terminat|exception|crash|assert|error|abort|dyld' | tail -35
  for x in "$HOME"/Library/Logs/DiagnosticReports/Synapse*.ips; do
    if test -f "$x"; then grep -Ei 'termination|exception|abort|asi"|reason|dyld|lastExceptionBacktrace|faultingThread' "$x" | cut -c1-1400 |head -15; fi
  done
  exit "$failure"
}
trap report ERR
args=(IPHONEOS_DEPLOYMENT_TARGET=18.4 -quiet -project SYNAPSE.xcodeproj -scheme Synapse -destination "platform=iOS Simulator,id=$target" -configuration Debug -derivedDataPath "$dest/dd")
xcodebuild "${args[@]}" build-for-testing
xcrun simctl install "$target" "$dest/dd/Build/Products/Debug-iphonesimulator/Synapse.app"
pid="$(xcrun simctl launch "$target" app.synapse.personal | awk '{print $NF}')"
sleep 9
kill -0 "$pid"
echo "Home screen process alive"
xcrun simctl openurl "$target" synapse://add
sleep 5
kill -0 "$pid"
echo "Quick-entry process alive"
xcrun simctl terminate "$target" app.synapse.personal
xcodebuild "${args[@]}" -parallel-testing-enabled NO -resultBundlePath "$dest/Synapse.xcresult" test-without-building
xcrun xcresulttool get test-results summary --path "$dest/Synapse.xcresult" | python3 -c 'import sys,json
s=json.load(sys.stdin)
print("Simulator:",s["result"],s["passedTests"],"passed of",s["totalTestCount"])
assert s["result"]=="Passed" and s["failedTests"]==0 and s["passedTests"]>0'
if ! xcrun xcresulttool export attachments --path "$dest/Synapse.xcresult" --output-path "$dest/Screens"; then
  echo "Откройте $dest/Synapse.xcresult в Xcode для просмотра вложений."
fi
