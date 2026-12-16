#!/bin/bash
# Свои иконки: картинки из папки CustomIcons превращаются в дополнительные иконки приложения
# (AppIcon-Custom1…6). Запускается сам перед созданием Xcode-проекта (XcodeGen preGenCommand).
cd "$(dirname "$0")/.." || exit 0
shopt -s nullglob nocaseglob
ASSETS="ProjectA/Assets.xcassets"
rm -rf "$ASSETS"/AppIcon-Custom*.appiconset "$ASSETS"/Preview-AppIcon-Custom*.imageset
i=0
for f in CustomIcons/*.png CustomIcons/*.jpg CustomIcons/*.jpeg CustomIcons/*.heic; do
  i=$((i + 1))
  if [ $i -gt 6 ]; then break; fi
  set_dir="$ASSETS/AppIcon-Custom$i.appiconset"
  prev_dir="$ASSETS/Preview-AppIcon-Custom$i.imageset"
  mkdir -p "$set_dir" "$prev_dir"
  tmp="/tmp/custom-icon-$i.jpg"
  if command -v sips >/dev/null 2>&1; then
    # без прозрачности и ровно 1024×1024
    sips -s format jpeg -s formatOptions 95 "$f" --out "$tmp" >/dev/null
    sips -z 1024 1024 -s format png "$tmp" --out "$set_dir/icon-1024.png" >/dev/null
    sips -z 180 180 -s format png "$tmp" --out "$prev_dir/preview.png" >/dev/null
  else
    cp "$f" "$set_dir/icon-1024.png"
    cp "$f" "$prev_dir/preview.png"
  fi
  cat > "$set_dir/Contents.json" <<'JSON'
{
  "images" : [ { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  cat > "$prev_dir/Contents.json" <<'JSON'
{
  "images" : [ { "filename" : "preview.png", "idiom" : "universal", "scale" : "3x" } ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  echo "Своя иконка $i: $f"
done
echo "Своих иконок: $i"
exit 0
