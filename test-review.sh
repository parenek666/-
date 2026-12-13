#!/usr/bin/env bash
# Run from a Mac with Xcode selected. Keep each run's result bundle intact.
set -euo pipefail
cd "$(dirname "$0")"
target=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next((d["udid"] for runtime,items in json.load(sys.stdin)["devices"].items() if "iOS" in runtime for d in items if d["name"].startswith("iPhone")), ""))')
if [ -z "$target" ]; then
  echo 'Нет доступного симулятора iPhone. Установите среду iOS в Xcode.'
  exit 1
fi
dest="build/review-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$dest"
xcrun simctl boot "$target" || true
xcrun simctl bootstatus "$target" -b
report() {
  set +e
  xcrun simctl spawn "$target" log show --style compact --last 12m --predicate 'process == "Synapse"' | grep -Ei 'fatal|terminat|exception|crash|assert|error|abort|dyld' | tail -35
  for x in "$HOME"/Library/Logs/DiagnosticReports/Synapse*.ips; do
    if test -f "$x"; then grep -Ei 'termination|exception|abort|asi"|reason|dyld|lastExceptionBacktrace|faultingThread' "$x" | cut -c1-1400 |head -15; fi
  done
}
trap report ERR
args=(-quiet -project SYNAPSE.xcodeproj -scheme Synapse -destination "platform=iOS Simulator,id=$target" -configuration Debug -derivedDataPath "$dest/dd")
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
if ! xcrun xcresulttool export attachments --path "$dest/Synapse.xcresult" --output-path "$dest/Screens"; then
  echo "Откройте $dest/Synapse.xcresult в Xcode для просмотра вложений."
fi
