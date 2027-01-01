#!/bin/bash
# Puts the first picture from CustomIcons/ into the app as the «Своя» icon. Runs on a Mac before
# the build, does nothing when the folder is empty.
set -e
cd "$(dirname "$0")/.."
picture=$(find CustomIcons -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.heic' \) 2>/dev/null | sort | head -1)
[ -z "$picture" ] && exit 0
echo "Own icon: $picture"
icon=App/Assets.xcassets/AppIcon-Custom.appiconset
preview=App/Assets.xcassets/Preview-Custom.imageset
mkdir -p "$icon" "$preview"

# Square from the middle, then 1024. JPEG in between drops transparency, which iOS does not allow in icons.
w=$(sips -g pixelWidth "$picture" | awk '/pixelWidth/ {print $2}')
h=$(sips -g pixelHeight "$picture" | awk '/pixelHeight/ {print $2}')
side=$(( w < h ? w : h ))
sips -s format jpeg -s formatOptions best -c "$side" "$side" "$picture" --out /tmp/icon.jpg >/dev/null
sips -s format png -z 1024 1024 /tmp/icon.jpg --out "$icon/icon.png" >/dev/null
sips -s format png -z 256 256 /tmp/icon.jpg --out "$preview/icon.png" >/dev/null
cat > "$icon/Contents.json" <<'JSON'
{ "images" : [ { "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ], "info" : { "author" : "xcode", "version" : 1 } }
JSON
cat > "$preview/Contents.json" <<'JSON'
{ "images" : [ { "filename" : "icon.png", "idiom" : "universal" } ], "info" : { "author" : "xcode", "version" : 1 } }
JSON
