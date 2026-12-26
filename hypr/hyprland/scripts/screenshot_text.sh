#!/bin/bash
# Reads the text in a region of the screen, or in the picture it is given, for the bar to show it and let it be selected
# (TextSelection.qml). With the bar closed, all of it is copied.
set -euo pipefail

notify() {
  notify-send -a "Text Recognition" "$@" >/dev/null 2>&1 || true
}

copy() {
  printf '%s' "$1" | wl-copy -t text/plain
  notify "Text copied" "$(printf '%s' "${1:0:160}" | tr '\n' ' ' | sed 's/&/\&amp;/g; s/</\&lt;/g')"
}

bar() {
  qs ipc -p "$HOME/.config/qsbar/shell.qml" call text "$@" 2>/dev/null
}

if [ "${1:-}" = --copy ]; then
  copy "$2"
  exit 0
fi

downloaded="${XDG_DATA_HOME:-$HOME/.local/share}/tessdata"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if ! command -v tesseract >/dev/null; then
  notify "tesseract is not installed" "sudo pacman -S tesseract tesseract-data-eng"
  exit 1
fi

# The languages turned on in Settings, or all of the downloaded ones with the bar closed.
if ! languages="$(bar begin)"; then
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
shown=""
if [ -n "$picture" ]; then
  bar open "" "$picture" && shown=1
else
  picture="$work/region.png"
  # Keeps the screen still behind the selection, like the other screenshots.
  hyprpicker -r -z >/dev/null 2>&1 &
  still=$!
  sleep 0.2
  region="$(slurp -d)" || region=""
  if [ -n "$region" ] && grim -g "$region" "$picture"; then
    bar open "$region" "$picture" && shown=1
  fi
  kill "$still" 2>/dev/null || true
  # Esc was pressed.
  [ -n "$region" ] || exit 0
fi

# Without any words the bar closes what it was showing.
give_up() {
  [ -z "$shown" ] || bar words "$picture" "" || true
  notify "$1"
  exit "$2"
}

# Three times bigger, because it was made for print and the text of a screen is small: half of the mistakes go away.
# As a single block, so the lines come in the order they are on the screen, and with only the spaces that are there: Chinese and
# Japanese have none and it makes them up. Two things far apart in a line would come with dozens, so one is enough.
ffmpeg -nostdin -loglevel error -i "file:$picture" -vf "scale=iw*3:-1:flags=bicubic,format=gray" -c:v pgm -f image2pipe - |
  tesseract - "$work/read" --tessdata-dir "$work" -l "$found" --psm 6 -c preserve_interword_spaces=1 -c page_separator= \
    -c tessedit_create_txt=1 -c tessedit_create_tsv=1 2>/dev/null || give_up "Could not read the text" 1
text="$(tr -s ' ' <"$work/read.txt" | cat -s)"
[[ "$text" =~ [^[:space:]] ]] || give_up "No text found" 0

if [ -z "$shown" ]; then
  copy "$text"
  exit 0
fi

# For each word its line, its place as a fraction of the picture, and the word itself, after a space if there is one before it.
# The places are only in the table, and the spaces and the empty lines only in the text, but both have the same words.
awk -F '\t' -v OFS='\t' '
  NR == FNR { text = text $0 "\n"; next }
  $1 == 1 { width = $9; height = $10 }
  $1 == 5 && $12 ~ /[^ ]/ {
    at = index(text, $12)
    before = substr(text, 1, at - 1)
    line += gsub(/\n/, "", before)
    text = substr(text, at + length($12))
    print line, $7 / width, $8 / height, $9 / width, $10 / height, (before == "" ? "" : " ") $12
  }
' <(printf '%s\n' "$text") "$work/read.tsv" >"$work/words"
bar words "$picture" "$work/words"
