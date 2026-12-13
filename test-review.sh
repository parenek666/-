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
xcodebuild -quiet -project SYNAPSE.xcodeproj -scheme Synapse -destination "platform=iOS Simulator,id=$target" -configuration Debug -resultBundlePath "$dest/Synapse.xcresult" CODE_SIGNING_ALLOWED=NO test
if ! xcrun xcresulttool export attachments --path "$dest/Synapse.xcresult" --output-path "$dest/Screens"; then
  echo "Откройте $dest/Synapse.xcresult в Xcode для просмотра вложений."
fi
