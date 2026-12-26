#!/bin/bash
# Copies the text in a region of the screen, or in the picture it is given.
set -euo pipefail

downloaded="${XDG_DATA_HOME:-$HOME/.local/share}/tessdata"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

notify() {
  notify-send -a "Text Recognition" "$@" >/dev/null 2>&1 || true
}

if ! command -v tesseract >/dev/null; then
  notify "tesseract is not installed" "sudo pacman -S tesseract tesseract-data-eng"
  exit 1
fi

# The languages turned on in Settings, or all of the downloaded ones with the bar closed.
if ! languages="$(qs ipc -p "$HOME/.config/qsbar/shell.qml" call screenshot languages 2>/dev/null)"; then
  languages=eng
  for file in "$downloaded"/*.traineddata; do
    languages+="+$(basename "$file" .traineddata)"
  done
fi

# tesseract reads a single folder, and they can be in two.
found=""
IFS=+ read -ra codes <<<"$languages"
for code in "${codes[@]}"; do
  for folder in "$downloaded" "${TESSDATA_PREFIX:-/usr/share/tessdata}"; do
    if [ -e "$folder/$code.traineddata" ] && [ ! -e "$work/$code.traineddata" ]; then
      ln -s "$folder/$code.traineddata" "$work/"
      found+="${found:++}$code"
    fi
  done
done
if [ -z "$found" ]; then
  notify "No language to read with" "Turn one on in Settings, under Text Recognition"
  exit 1
fi

picture="${1:-}"
if [ -z "$picture" ]; then
  picture="$work/region.png"
  # Keeps the screen still behind the selection, like the other screenshots.
  hyprpicker -r -z >/dev/null 2>&1 &
  still=$!
  sleep 0.2
  region="$(slurp -d)" || region=""
  [ -z "$region" ] || grim -g "$region" "$picture" || true
  kill "$still" 2>/dev/null || true
  # Esc was pressed.
  [ -n "$region" ] || exit 0
fi

# Three times bigger, because it was made for print and the text of a screen is small: half of the mistakes go away.
# As a single block, so the lines come in the order they are on the screen, and with only the spaces that are there: Chinese and
# Japanese have none and it makes them up. Two things far apart in a line would come with dozens, so one is enough.
if ! text="$(ffmpeg -nostdin -loglevel error -i "file:$picture" -vf "scale=iw*3:-1:flags=bicubic,format=gray" -c:v pgm -f image2pipe - |
  tesseract - - --tessdata-dir "$work" -l "$found" --psm 6 -c preserve_interword_spaces=1 -c page_separator= 2>/dev/null | tr -s ' ' | cat -s)"; then
  notify "Could not read the text"
  exit 1
fi

if [[ ! "$text" =~ [^[:space:]] ]]; then
  notify "No text found"
  exit 0
fi

printf '%s' "$text" | wl-copy -t text/plain
notify "Text copied" "$(printf '%s' "${text:0:160}" | tr '\n' ' ' | sed 's/&/\&amp;/g; s/</\&lt;/g')"
