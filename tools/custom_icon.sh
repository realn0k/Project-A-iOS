#!/bin/bash
# Puts up to six pictures from CustomIcons/ into the app as icons «Своя 1…6». Runs on a Mac before
# the build, does nothing when the folder is empty.
set -e
cd "$(dirname "$0")/.."
assets=App/Assets.xcassets
rm -rf "$assets"/AppIcon-Custom*.appiconset "$assets"/Preview-Custom*.imageset
n=0
find CustomIcons -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.heic' \) 2>/dev/null | sort | head -6 | while read -r picture; do
  n=$((n + 1))
  echo "Own icon $n: $picture"
  icon="$assets/AppIcon-Custom$n.appiconset"
  preview="$assets/Preview-Custom$n.imageset"
  mkdir -p "$icon" "$preview"
  # Square from the middle, then 1024. JPEG in between drops transparency, which iOS does not allow in icons.
  w=$(sips -g pixelWidth "$picture" | awk '/pixelWidth/ {print $2}')
  h=$(sips -g pixelHeight "$picture" | awk '/pixelHeight/ {print $2}')
  side=$(( w < h ? w : h ))
  sips -s format jpeg -s formatOptions best -c "$side" "$side" "$picture" --out /tmp/icon.jpg >/dev/null
  sips -s format png -z 1024 1024 /tmp/icon.jpg --out "$icon/icon.png" >/dev/null
  sips -s format png -z 256 256 /tmp/icon.jpg --out "$preview/icon.png" >/dev/null
  echo '{ "images" : [ { "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ], "info" : { "author" : "xcode", "version" : 1 } }' > "$icon/Contents.json"
  echo '{ "images" : [ { "filename" : "icon.png", "idiom" : "universal" } ], "info" : { "author" : "xcode", "version" : 1 } }' > "$preview/Contents.json"
done
