#!/bin/bash
cd "$(dirname "$0")" || exit 1

if ! command -v sips >/dev/null || ! command -v avconvert >/dev/null; then
  echo "This script needs a Mac."
  exit 1
fi
if [ ! -d media ]; then
  echo "No media folder here. Put this script next to index.html."
  exit 1
fi

mkdir -p media-web
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
shopt -s nullglob nocaseglob

list=""
seen=$'\n'
count=0
failed=""

shrink() {
  local w h max
  w=$(sips -g pixelWidth "$1" | awk '/pixelWidth/ {print $2}')
  h=$(sips -g pixelHeight "$1" | awk '/pixelHeight/ {print $2}')
  max=$(( w > h ? w : h ))
  [ "$max" -gt "$2" ] && max=$2
  sips -s format jpeg -s formatOptions "$3" -Z "$max" "$1" --out "$4" >/dev/null 2>&1 && [ -s "$4" ]
}

remember() {
  local safe=${1//\\/\\\\}
  safe=${safe//\"/\\\"}
  list="$list${list:+, }\"$safe\": \"$2\""
  count=$((count + 1))
}

for f in media/*.jpeg media/*.jpg; do
  file=${f##*/}
  name=${file%.*}
  case "$seen" in *$'\n'"$name"$'\n'*) continue ;; esac
  seen="$seen$name"$'\n'
  full="media-web/$name.jpg"
  thumb="media-web/$name.thumb.jpg"
  if [ ! -s "$full" ] || [ ! -s "$thumb" ] || [ "$f" -nt "$full" ]; then
    echo "$file"
    if shrink "$f" 1440 75 "$tmp/full.jpg" && shrink "$f" 320 65 "$tmp/thumb.jpg"; then
      mv -f "$tmp/thumb.jpg" "$thumb"
      mv -f "$tmp/full.jpg" "$full"
    else
      failed="$failed  $file"$'\n'
      continue
    fi
  fi
  remember "$name" ".jpg"
done

for f in media/*.mov media/*.mp4; do
  file=${f##*/}
  name=${file%.*}
  case "$seen" in *$'\n'"$name"$'\n'*) continue ;; esac
  seen="$seen$name"$'\n'
  full="media-web/$name.mp4"
  thumb="media-web/$name.thumb.jpg"
  if [ ! -s "$full" ] || [ "$f" -nt "$full" ]; then
    echo "$file"
    rm -f "$tmp/full.mp4" "$tmp"/*.png
    if avconvert -s "$f" -o "$tmp/full.mp4" -p Preset1280x720 >/dev/null 2>&1 && [ -s "$tmp/full.mp4" ]; then
      qlmanage -t -s 480 -o "$tmp" "$f" >/dev/null 2>&1
      for png in "$tmp"/*.png; do
        shrink "$png" 480 65 "$tmp/thumb.jpg" && mv -f "$tmp/thumb.jpg" "$thumb"
      done
      mv -f "$tmp/full.mp4" "$full"
    else
      failed="$failed  $file"$'\n'
      continue
    fi
  fi
  remember "$name" ".mp4"
done

printf '{%s}\n' "$list" > media-web/manifest.json
echo "Done: $count files. media is $(du -sh media | cut -f1), media-web is $(du -sh media-web | cut -f1)."
[ -n "$failed" ] && printf 'Could not convert these, so the page will use the originals:\n%s' "$failed"
exit 0
