#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
python3 generate_project.py
xcodebuild -project SYNAPSE.xcodeproj -scheme Synapse -configuration Release -sdk iphoneos -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
mkdir -p build/unsigned/Payload
ditto build/Build/Products/Release-iphoneos/Synapse.app build/unsigned/Payload/Synapse.app
(cd build/unsigned && zip -qr ../../SYNAPSE-unsigned.ipa Payload)
echo "Готово: SYNAPSE-unsigned.ipa — подпиши приложение и расширение своей подписью."
