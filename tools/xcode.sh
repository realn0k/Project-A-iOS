#!/bin/bash
# Picks the newest Xcode 16 on a build server. With another Xcode the default one is used.
xcode=$(ls -d /Applications/Xcode_16*.app 2>/dev/null | sort -V | tail -1)
if [ -n "$xcode" ]; then sudo xcode-select -s "$xcode"; fi
xcodebuild -version
