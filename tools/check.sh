#!/bin/bash
# Lists the compiler errors of the app, the widgets and the interface tests. Much faster than a build.
cd "$(dirname "$0")/.."
phone=(-sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios17.0)
platform=$(xcrun --sdk iphonesimulator --show-sdk-platform-path)/Developer
simulator=(-sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target arm64-apple-ios17.0-simulator
  -F "$platform/Library/Frameworks" -F "$platform/Library/PrivateFrameworks" -I "$platform/usr/lib")
code=0
check() {
  local name=$1; shift
  echo "== $name"
  xcrun swiftc -typecheck -swift-version 5 -module-name "$name" -D DEBUG -j 4 \
    -Xfrontend -warn-long-expression-type-checking=900 "$@" > "/tmp/$name.log" 2>&1 || code=1
  grep -E "(error|warning):" "/tmp/$name.log" | sed "s|$PWD/||" | sort -u
  echo "-- $(grep -cE "^/.*error:" "/tmp/$name.log") errors"
}
check ProjectA "${phone[@]}" App/*.swift Core/*.swift Shared/*.swift
check ProjectAWidgets "${phone[@]}" -application-extension Widgets/*.swift Core/*.swift Shared/*.swift
check Screens "${simulator[@]}" Tests/Screens/*.swift
echo "== Icons"
python3 tools/symbols.py || code=1
exit $code
