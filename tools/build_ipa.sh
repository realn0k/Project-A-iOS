#!/bin/bash
# Builds build/ProjectA-<version>-b<build>.ipa. AltStore signs it again with the user's Apple ID, so no
# certificate is needed here. The signature only carries the entitlements: without them AltStore would
# not create the shared folder of the app and its widgets.
set -eo pipefail
cd "$(dirname "$0")/.."
version=$(tr -d ' \r\n' < VERSION)
build=${BUILD:-20}
bash tools/custom_icon.sh
xcodegen --quiet
rm -rf build/ProjectA.xcarchive build/Payload build/*.ipa
xcodebuild archive -quiet -project ProjectA.xcodeproj -scheme ProjectA -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/ProjectA.xcarchive -derivedDataPath build/data \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO
mkdir -p build/Payload
cp -R build/ProjectA.xcarchive/Products/Applications/ProjectA.app build/Payload/
app=build/Payload/ProjectA.app
codesign --force --sign - --entitlements Support/Widgets.entitlements --generate-entitlement-der "$app/PlugIns/ProjectAWidgets.appex"
codesign --force --sign - --entitlements Support/App.entitlements --generate-entitlement-der "$app"
codesign --verify --deep --strict "$app"
(cd build && zip -qry "ProjectA-$version-b$build.ipa" Payload)
# Turns the addresses in a crash report into names.
(cd build/ProjectA.xcarchive/dSYMs && zip -qry ../../symbols.zip .)
ls -l build/*.ipa
