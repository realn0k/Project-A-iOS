#!/bin/bash
# Lists the compiler errors of the app and the widgets, file by file. Much faster than a build.
cd "$(dirname "$0")/.."
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
code=0
check() {
  local name=$1; shift
  echo "== $name"
  xcrun swiftc -typecheck -sdk "$sdk" -target arm64-apple-ios17.0 -swift-version 5 -module-name "$name" -D DEBUG -j 4 \
    -Xfrontend -warn-long-expression-type-checking=900 "$@" > "/tmp/$name.log" 2>&1 || code=1
  grep -E "(error|warning):" "/tmp/$name.log" | sed "s|$PWD/||" | sort -u
  echo "-- $(grep -cE "^/.*error:" "/tmp/$name.log") errors"
}
check ProjectA App/*.swift Core/*.swift Shared/*.swift
check ProjectAWidgets -application-extension Widgets/*.swift Core/*.swift Shared/*.swift
exit $code
